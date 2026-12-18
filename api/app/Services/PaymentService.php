<?php

namespace App\Services;

use App\Models\ActivityLog;
use App\Models\BankAccount;
use App\Models\Loan;
use App\Models\Payment;
use App\Models\PromiseToPay;
use Carbon\Carbon;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

/**
 * Payment posting — allocation waterfall penalty → interest →
 * principal → excess. Posting and reversal run inside transactions
 * (§A4 transaction-safe posting). No false success: the payment row
 * only exists after the loan balances are updated.
 */
class PaymentService
{
    /**
     * Compute the allocation for a proposed amount without persisting.
     */
    public function preview(
        Loan $loan,
        float $amount,
        ?array $scheduleAllocations = null,
    ): array {
        return $this->calculateAllocation($loan, $amount, $scheduleAllocations);
    }

    /**
     * @param  array<int, array{schedule_id: int|string, amount: int|float|string}>|null  $scheduleAllocations
     * @return array<string, mixed>
     */
    private function calculateAllocation(
        Loan $loan,
        float $amount,
        ?array $scheduleAllocations = null,
        bool $lockSchedules = false,
    ): array {
        $remaining = $amount;

        $penalty = min($remaining, (float) $loan->outstanding_penalty);
        $remaining -= $penalty;

        $interest = min($remaining, (float) $loan->outstanding_interest);
        $remaining -= $interest;

        $principal = min($remaining, (float) $loan->outstanding_principal);
        $remaining -= $principal;

        $remainingBalance = max(
            0,
            $loan->outstanding_principal + $loan->outstanding_interest
                + $loan->outstanding_penalty - $amount,
        );

        $allocation = [
            'amount' => $amount,
            'penalty' => round($penalty, 2),
            'interest' => round($interest, 2),
            'principal' => round($principal, 2),
            'excess' => round(max(0, $remaining), 2),
            'remaining_balance' => round($remainingBalance, 2),
        ];

        if ($scheduleAllocations !== null) {
            $normalizedAllocations = $this->normalizeScheduleAllocations(
                $loan,
                $scheduleAllocations,
                $lockSchedules,
            );
            $selectedAmount = round(
                array_sum(array_column($normalizedAllocations, 'amount')),
                2,
            );
            $scheduledAmount = round(
                $allocation['interest'] + $allocation['principal'],
                2,
            );

            if (abs($selectedAmount - $scheduledAmount) > 0.005) {
                throw ValidationException::withMessages([
                    'schedule_allocations' => [
                        'The payment must cover the selected installment amounts plus any outstanding penalties, without excess.',
                    ],
                ]);
            }

            $allocation['schedule_allocations'] = $normalizedAllocations;
        }

        return $allocation;
    }

    /**
     * Post a payment inside a transaction: update loan balances,
     * apply to open installments oldest-first, mark settled when
     * fully paid.
     */
    public function post(Loan $loan, array $data, int $collectorId): Payment
    {
        $idempotencyKey = $data['idempotency_key'] ?? null;
        if ($idempotencyKey !== null) {
            $existing = $this->idempotentPayment($loan, $idempotencyKey);
            if ($existing !== null) {
                return $existing;
            }
            $this->abortIfIdempotencyKeyBelongsToAnotherLoan($loan, $idempotencyKey);
        }

        abort_unless(in_array($loan->status, ['active', 'overdue', 'written_off']), 422, 'Payments can only be posted to active, overdue, or written-off loans.');

        $created = false;
        try {
            $payment = DB::transaction(function () use ($loan, $data, $collectorId, $idempotencyKey, &$created) {
                $amount = (float) $data['amount'];
                $loan = Loan::query()
                    ->whereKey($loan->id)
                    ->lockForUpdate()
                    ->firstOrFail();
                abort_unless(in_array($loan->status, ['active', 'overdue', 'written_off']), 422, 'Payments can only be posted to active, overdue, or written-off loans.');
                if ($idempotencyKey !== null) {
                    $existing = $this->idempotentPayment($loan, $idempotencyKey);
                    if ($existing !== null) {
                        return $existing;
                    }
                    $this->abortIfIdempotencyKeyBelongsToAnotherLoan($loan, $idempotencyKey);
                }

                $allocation = $this->calculateAllocation(
                    $loan,
                    $amount,
                    $data['schedule_allocations'] ?? null,
                    lockSchedules: isset($data['schedule_allocations']),
                );

                $payment = Payment::create([
                    'organization_id' => $loan->organization_id,
                    'loan_id' => $loan->id,
                    'borrower_id' => $loan->borrower_id,
                    'branch_id' => $loan->branch_id,
                    'receipt_no' => app(DocumentNumberGenerator::class)
                        ->receiptNumber((int) $loan->organization_id),
                    'idempotency_key' => $idempotencyKey,
                    'amount' => $amount,
                    'principal_paid' => $allocation['principal'],
                    'interest_paid' => $allocation['interest'],
                    'penalty_paid' => $allocation['penalty'],
                    'excess_amount' => $allocation['excess'],
                    'schedule_allocations' => $allocation['schedule_allocations'] ?? null,
                    'method' => $data['method'] ?? 'cash',
                    'bank_account_id' => $data['bank_account_id'] ?? null,
                    'status' => 'posted',
                    'paid_at' => $data['paid_at'] ?? now(),
                    'collected_by' => $collectorId,
                    'notes' => $data['notes'] ?? null,
                ]);
                $created = true;

                $loan->update([
                    'outstanding_penalty' => max(0, round($loan->outstanding_penalty - $allocation['penalty'], 2)),
                    'outstanding_interest' => max(0, round($loan->outstanding_interest - $allocation['interest'], 2)),
                    'outstanding_principal' => max(0, round($loan->outstanding_principal - $allocation['principal'], 2)),
                ]);

                if (isset($allocation['schedule_allocations'])) {
                    $scheduleIds = array_column($allocation['schedule_allocations'], 'schedule_id');
                    $schedules = $loan->schedules()
                        ->whereIn('id', $scheduleIds)
                        ->lockForUpdate()
                        ->get()
                        ->keyBy('id');

                    foreach ($allocation['schedule_allocations'] as $selected) {
                        $schedule = $schedules->get($selected['schedule_id']);
                        if ($schedule === null) {
                            continue;
                        }

                        $amountPaid = round($schedule->amount_paid + $selected['amount'], 2);
                        $schedule->update([
                            'amount_paid' => $amountPaid,
                            'status' => $amountPaid >= $schedule->amount_due - 0.005
                                ? 'paid'
                                : 'partial',
                        ]);
                    }
                } else {
                    // Apply unallocated payments to open installments oldest-first,
                    // and persist the exact result. Without this ledger a later
                    // reversal would have to guess from the newest installment and
                    // could undo a different receipt's allocation.
                    $toApply = $allocation['interest'] + $allocation['principal'];
                    $appliedScheduleAllocations = [];
                    foreach (
                        $loan->schedules()
                            ->whereColumn('amount_paid', '<', 'amount_due')
                            ->orderBy('due_date')
                            ->lockForUpdate()
                            ->get() as $schedule
                    ) {
                        if ($toApply <= 0) {
                            break;
                        }
                        $due = round($schedule->amount_due - $schedule->amount_paid, 2);
                        $applied = round(min($due, $toApply), 2);
                        $schedule->update([
                            'amount_paid' => round($schedule->amount_paid + $applied, 2),
                            'status' => $applied >= $due - 0.005 ? 'paid' : 'partial',
                        ]);
                        if ($applied > 0.004) {
                            $appliedScheduleAllocations[] = [
                                'schedule_id' => (int) $schedule->id,
                                'amount' => $applied,
                            ];
                        }
                        $toApply = round($toApply - $applied, 2);
                    }
                    if ($appliedScheduleAllocations !== []) {
                        $payment->update([
                            'schedule_allocations' => $appliedScheduleAllocations,
                        ]);
                    }
                }

                $this->refreshDelinquencyStatus($loan);

                $totalOutstanding = $loan->outstanding_principal
                    + $loan->outstanding_interest
                    + $loan->outstanding_penalty;
                if ($totalOutstanding <= 0.005) {
                    $loan->update(['status' => 'settled']);
                    $totalOutstanding = 0;
                }

                $payment->update([
                    'remaining_balance' => round(max(0, $totalOutstanding), 2),
                ]);

                app(AccountingPoster::class)->postPayment($payment, $loan->fresh(), $collectorId);

                // A payment on or before the promised date keeps the promise.
                $paidDate = Carbon::parse($payment->paid_at)->toDateString();
                PromiseToPay::where('loan_id', $loan->id)
                    ->where('status', 'open')
                    ->whereDate('promised_date', '>=', $paidDate)
                    ->update(['status' => 'kept', 'resolved_at' => now()]);

                ActivityLog::record('payment.posted', 'payment', $payment->id, [
                    'loan_id' => $loan->id,
                    'amount' => $amount,
                ], $payment->organization_id);

                return $payment->fresh(['loan', 'borrower']);
            });
        } catch (QueryException $exception) {
            if ($idempotencyKey !== null) {
                $existing = $this->idempotentPayment($loan, $idempotencyKey);
                if ($existing !== null) {
                    return $existing;
                }
                $this->abortIfIdempotencyKeyBelongsToAnotherLoan($loan, $idempotencyKey);
            }

            throw $exception;
        }

        if (! $created) {
            return $payment;
        }

        app(OpsNotifier::class)->notifyOrg(
            $payment->organization_id,
            'payment_posted',
            'Payment posted',
            sprintf(
                'Payment %s of ₱%s received for loan %s (%s).',
                $payment->receipt_no,
                number_format((float) $payment->amount, 2),
                $payment->loan?->loan_no ?? "#{$payment->loan_id}",
                $payment->borrower
                    ? trim("{$payment->borrower->first_name} {$payment->borrower->last_name}")
                    : 'borrower',
            ),
            loanId: $payment->loan_id,
            paymentId: $payment->id,
            branchId: $payment->branch_id === null ? null : (int) $payment->branch_id,
            permission: 'payments.view',
        );

        if ($payment->loan?->status === 'settled') {
            app(OpsNotifier::class)->notifyOrg(
                $payment->organization_id,
                'loan_settled',
                'Loan settled',
                sprintf(
                    'Loan %s (%s) is fully settled.',
                    $payment->loan->loan_no,
                    $payment->borrower
                        ? trim("{$payment->borrower->first_name} {$payment->borrower->last_name}")
                        : 'borrower',
                ),
                loanId: $payment->loan_id,
                paymentId: $payment->id,
                branchId: $payment->branch_id === null ? null : (int) $payment->branch_id,
                permission: 'payments.view',
            );
        }

        return $payment;
    }

    /**
     * Reverse a posted payment: restore loan balances and installments.
     */
    public function reverse(Payment $payment, string $reason, int $byUserId): Payment
    {
        abort_if($payment->status === 'reversed', 422, 'Payment is already reversed.');

        $payment = DB::transaction(function () use ($payment, $reason, $byUserId) {
            $payment = Payment::query()
                ->whereKey($payment->id)
                ->lockForUpdate()
                ->firstOrFail();
            abort_if($payment->status === 'reversed', 422, 'Payment is already reversed.');

            $loan = $payment->loan()->lockForUpdate()->firstOrFail();
            $firstRestructuredAt = $loan->schedules()
                ->whereNotNull('restructured_at')
                ->min('restructured_at');
            if (
                $firstRestructuredAt !== null
                && Carbon::parse($payment->paid_at)->lessThan(Carbon::parse($firstRestructuredAt))
            ) {
                abort(422, 'Payments made before a loan restructure cannot be reversed automatically because their balances were moved into the replacement schedule.');
            }

            $loan->update([
                'outstanding_penalty' => round($loan->outstanding_penalty + $payment->penalty_paid, 2),
                'outstanding_interest' => round($loan->outstanding_interest + $payment->interest_paid, 2),
                'outstanding_principal' => round($loan->outstanding_principal + $payment->principal_paid, 2),
                'status' => $loan->status === 'settled' ? 'active' : $loan->status,
            ]);

            if (is_array($payment->schedule_allocations) && $payment->schedule_allocations !== []) {
                $scheduleIds = array_column($payment->schedule_allocations, 'schedule_id');
                $schedules = $loan->schedules()
                    ->whereIn('id', $scheduleIds)
                    ->lockForUpdate()
                    ->get()
                    ->keyBy('id');

                foreach ($payment->schedule_allocations as $selected) {
                    $schedule = $schedules->get($selected['schedule_id']);
                    if ($schedule === null) {
                        continue;
                    }

                    $amountPaid = max(
                        0,
                        round($schedule->amount_paid - $selected['amount'], 2),
                    );
                    $schedule->update([
                        'amount_paid' => $amountPaid,
                        'status' => $amountPaid <= 0.005
                            ? 'pending'
                            : ($amountPaid >= $schedule->amount_due - 0.005
                                ? 'paid'
                                : 'partial'),
                    ]);
                }
            } else {
                // Roll back legacy FIFO payments newest-first.
                $toRollBack = $payment->remaining_balance === null
                    ? (float) $payment->amount
                    : (float) $payment->interest_paid + (float) $payment->principal_paid;
                foreach (
                    $loan->schedules()
                        ->where('amount_paid', '>', 0)
                        ->orderByDesc('due_date')
                        ->lockForUpdate()
                        ->get() as $schedule
                ) {
                    if ($toRollBack <= 0) {
                        break;
                    }
                    $rollback = min((float) $schedule->amount_paid, $toRollBack);
                    $amountPaid = round($schedule->amount_paid - $rollback, 2);
                    $schedule->update([
                        'amount_paid' => $amountPaid,
                        'status' => $amountPaid <= 0.005 ? 'pending' : 'partial',
                    ]);
                    $toRollBack -= $rollback;
                }
            }

            $this->refreshDelinquencyStatus($loan);

            if ($payment->reconciled_at !== null && $payment->bank_account_id !== null) {
                BankAccount::withoutGlobalScopes()
                    ->where('organization_id', $payment->organization_id)
                    ->whereKey($payment->bank_account_id)
                    ->lockForUpdate()
                    ->firstOrFail()
                    ->decrement('balance', $payment->amount);
            }

            $payment->update([
                'status' => 'reversed',
                'reversal_reason' => $reason,
                'reversed_at' => now(),
            ]);

            app(AccountingPoster::class)->postPaymentReversal($payment, $reason, $byUserId);

            ActivityLog::record('payment.reversed', 'payment', $payment->id, [
                'reason' => $reason,
            ], $payment->organization_id);

            return $payment->fresh();
        });

        app(OpsNotifier::class)->notifyOrg(
            $payment->organization_id,
            'payment_reversed',
            'Payment reversed',
            sprintf(
                'Payment %s of ₱%s was reversed. Reason: %s',
                $payment->receipt_no,
                number_format((float) $payment->amount, 2),
                $reason,
            ),
            loanId: $payment->loan_id,
            paymentId: $payment->id,
            branchId: $payment->branch_id === null ? null : (int) $payment->branch_id,
            permission: 'payments.view',
        );

        return $payment;
    }

    private function refreshDelinquencyStatus(Loan $loan): void
    {
        if (! in_array($loan->status, ['active', 'overdue'], true)) {
            return;
        }

        $hasOverdueInstallment = $loan->schedules()
            ->whereColumn('amount_paid', '<', 'amount_due')
            ->whereDate('due_date', '<', now()->toDateString())
            ->exists();
        $status = $hasOverdueInstallment ? 'overdue' : 'active';
        if ($loan->status !== $status) {
            $loan->update(['status' => $status]);
        }
    }

    private function idempotentPayment(Loan $loan, string $key): ?Payment
    {
        return Payment::withoutGlobalScopes()
            ->where('organization_id', $loan->organization_id)
            ->where('loan_id', $loan->id)
            ->where('idempotency_key', $key)
            ->first()?->load(['loan', 'borrower']);
    }

    private function abortIfIdempotencyKeyBelongsToAnotherLoan(Loan $loan, string $key): void
    {
        $existsElsewhere = Payment::withoutGlobalScopes()
            ->where('organization_id', $loan->organization_id)
            ->where('idempotency_key', $key)
            ->where('loan_id', '!=', $loan->id)
            ->exists();

        if ($existsElsewhere) {
            throw ValidationException::withMessages([
                'idempotency_key' => ['This idempotency key was already used for a different loan.'],
            ]);
        }
    }

    /**
     * @param  array<int, array{schedule_id: int|string, amount: int|float|string}>  $scheduleAllocations
     * @return array<int, array{schedule_id: int, amount: float}>
     */
    private function normalizeScheduleAllocations(
        Loan $loan,
        array $scheduleAllocations,
        bool $lockSchedules,
    ): array {
        if ($scheduleAllocations === []) {
            throw ValidationException::withMessages([
                'schedule_allocations' => ['Select at least one unpaid installment.'],
            ]);
        }

        $scheduleIds = [];
        foreach ($scheduleAllocations as $selected) {
            if (
                ! is_array($selected)
                || ! is_numeric($selected['schedule_id'] ?? null)
                || ! is_numeric($selected['amount'] ?? null)
            ) {
                throw ValidationException::withMessages([
                    'schedule_allocations' => [
                        'Each installment selection must include a valid id and amount.',
                    ],
                ]);
            }

            $scheduleIds[] = (int) $selected['schedule_id'];
        }

        if (
            count($scheduleIds) !== count(array_unique($scheduleIds))
            || in_array(0, $scheduleIds, true)
        ) {
            throw ValidationException::withMessages([
                'schedule_allocations' => ['Installments must be selected only once.'],
            ]);
        }

        $query = $loan->schedules()->whereIn('id', $scheduleIds);
        if ($lockSchedules) {
            $query->lockForUpdate();
        }
        $schedules = $query->get()->keyBy('id');

        if ($schedules->count() !== count($scheduleIds)) {
            throw ValidationException::withMessages([
                'schedule_allocations' => [
                    'One or more selected installments do not belong to this loan.',
                ],
            ]);
        }

        $normalized = [];
        foreach ($scheduleAllocations as $selected) {
            $scheduleId = (int) $selected['schedule_id'];
            $schedule = $schedules->get($scheduleId);
            $amount = round((float) $selected['amount'], 2);
            $balance = round(
                (float) $schedule->amount_due - (float) $schedule->amount_paid,
                2,
            );

            if ($amount < 0.01 || $balance <= 0.005 || $amount > $balance + 0.005) {
                throw ValidationException::withMessages([
                    'schedule_allocations' => [
                        "The amount for installment {$schedule->installment_no} must be greater than zero and no more than its remaining balance.",
                    ],
                ]);
            }

            $normalized[] = [
                'schedule_id' => $scheduleId,
                'amount' => min($amount, $balance),
            ];
        }

        return $normalized;
    }
}
