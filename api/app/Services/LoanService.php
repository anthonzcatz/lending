<?php

namespace App\Services;

use App\Models\ActivityLog;
use App\Models\Loan;
use App\Models\LoanSchedule;
use App\Models\Payment;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

/**
 * Loan lifecycle: application → approval → schedule generation →
 * settlement → restructure. Schedule generation runs inside a
 * transaction so a loan never exists with a partial schedule.
 */
class LoanService
{
    public function __construct(
        private readonly RepaymentScheduleService $repaymentSchedules,
    ) {}

    /**
     * Approve + disburse a pending loan and generate its amortization
     * schedule (flat or diminishing interest).
     */
    public function approve(
        Loan $loan,
        int $approvedBy,
        ?string $disbursedAt = null,
        ?string $firstPaymentDate = null,
    ): Loan {
        abort_if($loan->status !== 'pending', 422, 'Loan is not pending approval.');

        $disbursed = Carbon::parse($disbursedAt ?? now()->toDateString())
            ->startOfDay();
        abort_if(
            $disbursed->isFuture(),
            422,
            'The actual release date cannot be in the future.',
        );

        $frequency = $this->repaymentSchedules->normalizeFrequency(
            $loan->repayment_frequency,
        );
        $requestedFirstPayment = $firstPaymentDate
            ? Carbon::parse($firstPaymentDate)
            : ($loan->first_payment_date
                ? Carbon::parse($loan->first_payment_date)
                : null);
        $storedFirstPaymentIsStale = $firstPaymentDate === null
            && $requestedFirstPayment !== null
            && $requestedFirstPayment->lessThanOrEqualTo($disbursed);
        $repaymentDay = $loan->repayment_day_of_month
            ? (int) $loan->repayment_day_of_month
            : null;
        $firstPayment = $storedFirstPaymentIsStale
            ? $this->repaymentSchedules->nextDateAfterRelease(
                $disbursed,
                $frequency,
                $repaymentDay,
                $requestedFirstPayment,
            )
            : $this->repaymentSchedules->resolveFirstPaymentDate(
                $disbursed,
                $frequency,
                $repaymentDay,
                $requestedFirstPayment,
            );

        $loan = DB::transaction(function () use (
            $loan,
            $approvedBy,
            $disbursed,
            $frequency,
            $firstPayment,
        ) {
            $lockedLoan = Loan::query()
                ->lockForUpdate()
                ->findOrFail($loan->id);
            abort_if(
                $lockedLoan->status !== 'pending',
                422,
                'Loan is not pending approval.',
            );

            $lockedLoan->update([
                'status' => 'active',
                'disbursed_at' => $disbursed->toDateString(),
                'first_payment_date' => $firstPayment->toDateString(),
                'repayment_frequency' => $frequency,
                'approved_by' => $approvedBy,
                'outstanding_principal' => $lockedLoan->principal,
                'outstanding_interest' => $lockedLoan->interest_amount,
            ]);

            $this->generateSchedule($lockedLoan);

            app(AccountingPoster::class)->postDisbursement(
                $lockedLoan,
                $approvedBy,
            );

            ActivityLog::record('loan.approved', 'loan', $lockedLoan->id);

            return $lockedLoan->fresh(['schedules', 'borrower']);
        });

        app(OpsNotifier::class)->notifyOrg(
            $loan->organization_id,
            'loan_approved',
            'Loan approved',
            sprintf(
                'Loan %s for %s (₱%s) has been approved and disbursed.',
                $loan->loan_no,
                $loan->borrower
                    ? trim("{$loan->borrower->first_name} {$loan->borrower->last_name}")
                    : 'borrower',
                number_format((float) $loan->principal, 2),
            ),
            loanId: $loan->id,
            branchId: $loan->branch_id === null ? null : (int) $loan->branch_id,
            permission: 'loans.view',
        );

        return $loan;
    }

    public function generateSchedule(
        Loan $loan,
        ?Carbon $scheduleStartDate = null,
        bool $append = false,
    ): void {
        if (! $append) {
            $loan->schedules()->delete();
        }
        $plan = $this->repaymentSchedules->build(
            $loan,
            $scheduleStartDate
                ?? Carbon::parse($loan->disbursed_at ?? now()->toDateString()),
        );
        $installmentOffset = $append
            ? (int) $loan->schedules()->max('installment_no')
            : 0;

        $loan->update([
            'first_payment_date' => $plan['first_payment_date'],
            'maturity_date' => $plan['maturity_date'],
        ]);

        foreach ($plan['installments'] as $index => $installment) {
            LoanSchedule::create([
                'loan_id' => $loan->id,
                'installment_no' => $installmentOffset + $index + 1,
                ...$installment,
            ]);
        }
    }

    /**
     * Early settlement: a payment that clears the full outstanding
     * balance marks the loan settled and closes open installments.
     */
    public function settle(
        Loan $loan,
        float $amount,
        string $method,
        int $collectorId,
        ?string $idempotencyKey = null,
    ): Loan {
        if ($idempotencyKey !== null && $this->settlementPaymentExists($loan, $idempotencyKey)) {
            return $loan->fresh(['borrower']);
        }

        $settledLoan = DB::transaction(function () use ($loan, $amount, $method, $collectorId, $idempotencyKey) {
            $lockedLoan = Loan::query()
                ->lockForUpdate()
                ->findOrFail($loan->id);
            if ($idempotencyKey !== null && $this->settlementPaymentExists($lockedLoan, $idempotencyKey)) {
                return $lockedLoan->fresh(['borrower']);
            }
            abort_unless(
                in_array($lockedLoan->status, ['active', 'overdue']),
                422,
                'Only active loans can be settled.',
            );

            $outstanding = round(
                $lockedLoan->outstanding_principal
                    + $lockedLoan->outstanding_interest
                    + $lockedLoan->outstanding_penalty,
                2,
            );
            if ($amount + 0.005 < $outstanding) {
                throw ValidationException::withMessages([
                    'amount' => ['Settlement payment must cover the full outstanding balance.'],
                ]);
            }

            app(PaymentService::class)->post($lockedLoan, [
                'amount' => $amount,
                'method' => $method,
                'idempotency_key' => $idempotencyKey,
            ], $collectorId);

            $freshLoan = $lockedLoan->fresh(['borrower']);
            abort_unless(
                $freshLoan->status === 'settled',
                422,
                'Settlement payment did not fully settle the loan.',
            );
            ActivityLog::record('loan.settled', 'loan', $freshLoan->id, ['amount' => $amount]);

            return $freshLoan;
        });

        return $settledLoan;
    }

    private function settlementPaymentExists(Loan $loan, string $idempotencyKey): bool
    {
        return Payment::withoutGlobalScopes()
            ->where('organization_id', $loan->organization_id)
            ->where('loan_id', $loan->id)
            ->where('idempotency_key', $idempotencyKey)
            ->exists();
    }

    /**
     * Restructure: new term/rate on the outstanding principal.
     * Old open installments are closed and a new schedule generated.
     */
    public function restructure(Loan $loan, int $termMonths, float $rate, string $reason): Loan
    {
        abort_unless(in_array($loan->status, ['active', 'overdue']), 422, 'Only active loans can be restructured.');

        return DB::transaction(function () use ($loan, $termMonths, $rate, $reason) {
            $loan = Loan::query()
                ->lockForUpdate()
                ->findOrFail($loan->id);
            abort_unless(in_array($loan->status, ['active', 'overdue']), 422, 'Only active loans can be restructured.');

            $principal = (float) $loan->outstanding_principal;
            $interest = round(
                $loan->interest_type === 'diminishing'
                    ? $principal * ($rate / 100 / 12) * (($termMonths + 1) / 2)
                    : $principal * ($rate / 100) * ($termMonths / 12),
                2,
            );

            $restructuredAt = now();
            $loan->schedules()
                ->whereColumn('amount_paid', '<', 'amount_due')
                ->orderBy('installment_no')
                ->lockForUpdate()
                ->get()
                ->each(function (LoanSchedule $schedule) use ($restructuredAt): void {
                    $originalAmountDue = round((float) $schedule->amount_due, 2);
                    $amountAlreadyPaid = min(
                        $originalAmountDue,
                        round((float) $schedule->amount_paid, 2),
                    );
                    $paidRatio = $originalAmountDue > 0
                        ? $amountAlreadyPaid / $originalAmountDue
                        : 0.0;
                    $principalAlreadyPaid = round(
                        (float) $schedule->principal_due * $paidRatio,
                        2,
                    );
                    $interestAlreadyPaid = round(
                        (float) $schedule->interest_due * $paidRatio,
                        2,
                    );
                    // Keep principal + interest exactly equal to the amount
                    // already applied while preserving the original demand in
                    // the audit-only original_* columns.
                    $interestAlreadyPaid = round(
                        $interestAlreadyPaid
                            + ($amountAlreadyPaid - $principalAlreadyPaid - $interestAlreadyPaid),
                        2,
                    );

                    $schedule->update([
                        'original_amount_due' => $originalAmountDue,
                        'original_principal_due' => round((float) $schedule->principal_due, 2),
                        'original_interest_due' => round((float) $schedule->interest_due, 2),
                        'amount_due' => $amountAlreadyPaid,
                        'principal_due' => max(0.0, $principalAlreadyPaid),
                        'interest_due' => max(0.0, $interestAlreadyPaid),
                        'status' => 'restructured',
                        'restructured_at' => $restructuredAt,
                    ]);
                });

            $effectiveDate = now()->startOfDay();
            $frequency = $this->repaymentSchedules->normalizeFrequency(
                $loan->repayment_frequency,
            );
            $firstPaymentDate = $this->repaymentSchedules->nextDateAfterRelease(
                $effectiveDate,
                $frequency,
                $loan->repayment_day_of_month
                    ? (int) $loan->repayment_day_of_month
                    : null,
                $loan->first_payment_date
                    ? Carbon::parse($loan->first_payment_date)
                    : null,
            );

            $loan->update([
                'principal' => $principal,
                'interest_rate' => $rate,
                'interest_amount' => $interest,
                'total_payable' => $principal + $interest,
                'outstanding_principal' => $principal,
                'outstanding_interest' => $interest,
                'term_months' => $termMonths,
                'status' => 'active',
                'first_payment_date' => $firstPaymentDate->toDateString(),
                'maturity_date' => null,
                'notes' => trim(($loan->notes ?? '')."\nRestructured: {$reason}"),
            ]);

            $this->generateSchedule($loan, $effectiveDate, append: true);
            ActivityLog::record('loan.restructured', 'loan', $loan->id, [
                'term_months' => $termMonths,
                'rate' => $rate,
                'reason' => $reason,
            ]);

            return $loan->fresh(['schedules']);
        });
    }
}
