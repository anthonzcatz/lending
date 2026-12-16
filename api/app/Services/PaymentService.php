<?php

namespace App\Services;

use App\Models\ActivityLog;
use App\Models\Loan;
use App\Models\Payment;
use Illuminate\Support\Facades\DB;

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
    public function preview(Loan $loan, float $amount): array
    {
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

        return [
            'amount' => $amount,
            'penalty' => round($penalty, 2),
            'interest' => round($interest, 2),
            'principal' => round($principal, 2),
            'excess' => round(max(0, $remaining), 2),
            'remaining_balance' => round($remainingBalance, 2),
        ];
    }

    /**
     * Post a payment inside a transaction: update loan balances,
     * apply to open installments oldest-first, mark settled when
     * fully paid.
     */
    public function post(Loan $loan, array $data, int $collectorId): Payment
    {
        abort_unless(in_array($loan->status, ['active', 'overdue', 'written_off']), 422, 'Payments can only be posted to active, overdue, or written-off loans.');

        $payment = DB::transaction(function () use ($loan, $data, $collectorId) {
            $amount = (float) $data['amount'];
            $allocation = $this->preview($loan->fresh(), $amount);

            $payment = Payment::create([
                'organization_id' => $loan->organization_id,
                'loan_id' => $loan->id,
                'borrower_id' => $loan->borrower_id,
                'branch_id' => $loan->branch_id,
                'receipt_no' => $this->nextReceiptNo(),
                'amount' => $amount,
                'principal_paid' => $allocation['principal'],
                'interest_paid' => $allocation['interest'],
                'penalty_paid' => $allocation['penalty'],
                'excess_amount' => $allocation['excess'],
                'method' => $data['method'] ?? 'cash',
                'status' => 'posted',
                'paid_at' => $data['paid_at'] ?? now(),
                'collected_by' => $collectorId,
                'notes' => $data['notes'] ?? null,
            ]);

            $loan->update([
                'outstanding_penalty' => max(0, round($loan->outstanding_penalty - $allocation['penalty'], 2)),
                'outstanding_interest' => max(0, round($loan->outstanding_interest - $allocation['interest'], 2)),
                'outstanding_principal' => max(0, round($loan->outstanding_principal - $allocation['principal'], 2)),
            ]);

            // Apply to open installments oldest-first.
            $toApply = $amount;
            foreach (
                $loan->schedules()
                    ->whereColumn('amount_paid', '<', 'amount_due')
                    ->orderBy('due_date')
                    ->lockForUpdate()
                    ->get() as $schedule
            ) {
                if ($toApply <= 0) break;
                $due = $schedule->amount_due - $schedule->amount_paid;
                $applied = min($due, $toApply);
                $schedule->update([
                    'amount_paid' => round($schedule->amount_paid + $applied, 2),
                    'status' => $applied >= $due - 0.005 ? 'paid' : 'partial',
                ]);
                $toApply -= $applied;
            }

            $totalOutstanding = $loan->outstanding_principal
                + $loan->outstanding_interest
                + $loan->outstanding_penalty;
            if ($totalOutstanding <= 0.005) {
                $loan->update(['status' => 'settled']);
            }

            app(AccountingPoster::class)->postPayment($payment, $loan->fresh(), $collectorId);

            // A payment on or before the promised date keeps the promise.
            $paidDate = \Carbon\Carbon::parse($payment->paid_at)->toDateString();
            \App\Models\PromiseToPay::where('loan_id', $loan->id)
                ->where('status', 'open')
                ->whereDate('promised_date', '>=', $paidDate)
                ->update(['status' => 'kept', 'resolved_at' => now()]);

            ActivityLog::record('payment.posted', Payment::class, $payment->id, [
                'loan_id' => $loan->id,
                'amount' => $amount,
            ], $payment->organization_id);

            return $payment->fresh(['loan', 'borrower']);
        });

        $settled = $payment->loan?->status === 'settled';
        app(OpsNotifier::class)->notifyOrg(
            $payment->organization_id,
            $settled ? 'loan_settled' : 'payment_posted',
            $settled ? 'Loan settled' : 'Payment posted',
            sprintf(
                'Payment %s of ₱%s received for loan %s (%s)%s.',
                $payment->receipt_no,
                number_format((float) $payment->amount, 2),
                $payment->loan?->loan_no ?? "#{$payment->loan_id}",
                $payment->borrower
                    ? trim("{$payment->borrower->first_name} {$payment->borrower->last_name}")
                    : 'borrower',
                $settled ? ' — loan fully settled' : '',
            ),
            loanId: $payment->loan_id,
            paymentId: $payment->id,
        );

        return $payment;
    }

    /**
     * Reverse a posted payment: restore loan balances and installments.
     */
    public function reverse(Payment $payment, string $reason, int $byUserId): Payment
    {
        abort_if($payment->status === 'reversed', 422, 'Payment is already reversed.');

        $payment = DB::transaction(function () use ($payment, $reason) {
            $loan = $payment->loan()->lockForUpdate()->firstOrFail();

            $loan->update([
                'outstanding_penalty' => round($loan->outstanding_penalty + $payment->penalty_paid, 2),
                'outstanding_interest' => round($loan->outstanding_interest + $payment->interest_paid, 2),
                'outstanding_principal' => round($loan->outstanding_principal + $payment->principal_paid, 2),
                'status' => $loan->status === 'settled' ? 'active' : $loan->status,
            ]);

            // Roll back applied installments newest-first.
            $toRollBack = $payment->amount;
            foreach (
                $loan->schedules()
                    ->where('amount_paid', '>', 0)
                    ->orderByDesc('due_date')
                    ->lockForUpdate()
                    ->get() as $schedule
            ) {
                if ($toRollBack <= 0) break;
                $rollback = min((float) $schedule->amount_paid, $toRollBack);
                $schedule->update([
                    'amount_paid' => round($schedule->amount_paid - $rollback, 2),
                    'status' => 'partial',
                ]);
                $toRollBack -= $rollback;
            }

            $payment->update([
                'status' => 'reversed',
                'reversal_reason' => $reason,
                'reversed_at' => now(),
            ]);

            app(AccountingPoster::class)->postPaymentReversal($payment, $reason, null);

            ActivityLog::record('payment.reversed', Payment::class, $payment->id, [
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
        );

        return $payment;
    }

    private function nextReceiptNo(): string
    {
        $year = now()->format('Y');
        $seq = Payment::withoutGlobalScopes()
            ->whereYear('created_at', now()->year)
            ->count() + 1;
        return sprintf('RCPT-%s-%06d', $year, $seq);
    }
}
