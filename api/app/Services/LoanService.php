<?php

namespace App\Services;

use App\Models\ActivityLog;
use App\Models\Loan;
use App\Models\LoanSchedule;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;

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
        );

        return $loan;
    }

    public function generateSchedule(
        Loan $loan,
        ?Carbon $scheduleStartDate = null,
    ): void {
        $loan->schedules()->delete();
        $plan = $this->repaymentSchedules->build(
            $loan,
            $scheduleStartDate
                ?? Carbon::parse($loan->disbursed_at ?? now()->toDateString()),
        );

        $loan->update([
            'first_payment_date' => $plan['first_payment_date'],
            'maturity_date' => $plan['maturity_date'],
        ]);

        foreach ($plan['installments'] as $index => $installment) {
            LoanSchedule::create([
                'loan_id' => $loan->id,
                'installment_no' => $index + 1,
                ...$installment,
            ]);
        }
    }

    /**
     * Early settlement: a payment that clears the full outstanding
     * balance marks the loan settled and closes open installments.
     */
    public function settle(Loan $loan, float $amount): Loan
    {
        abort_unless(in_array($loan->status, ['active', 'overdue']), 422, 'Only active loans can be settled.');

        $loan = DB::transaction(function () use ($loan, $amount) {
            $loan->update([
                'outstanding_principal' => 0,
                'outstanding_interest' => 0,
                'outstanding_penalty' => 0,
                'status' => 'settled',
            ]);
            $loan->schedules()
                ->whereColumn('amount_paid', '<', 'amount_due')
                ->update(['amount_paid' => DB::raw('amount_due'), 'status' => 'paid']);
            ActivityLog::record('loan.settled', 'loan', $loan->id, ['amount' => $amount]);

            return $loan->fresh(['borrower']);
        });

        app(OpsNotifier::class)->notifyOrg(
            $loan->organization_id,
            'loan_settled',
            'Loan settled',
            sprintf(
                'Loan %s (%s) is fully settled.',
                $loan->loan_no,
                $loan->borrower
                    ? trim("{$loan->borrower->first_name} {$loan->borrower->last_name}")
                    : 'borrower',
            ),
            loanId: $loan->id,
        );

        return $loan;
    }

    /**
     * Restructure: new term/rate on the outstanding principal.
     * Old open installments are closed and a new schedule generated.
     */
    public function restructure(Loan $loan, int $termMonths, float $rate, string $reason): Loan
    {
        abort_unless(in_array($loan->status, ['active', 'overdue']), 422, 'Only active loans can be restructured.');

        return DB::transaction(function () use ($loan, $termMonths, $rate, $reason) {
            $principal = (float) $loan->outstanding_principal;
            $interest = round(
                $loan->interest_type === 'diminishing'
                    ? $principal * ($rate / 100 / 12) * (($termMonths + 1) / 2)
                    : $principal * ($rate / 100) * ($termMonths / 12),
                2,
            );

            $loan->schedules()
                ->whereColumn('amount_paid', '<', 'amount_due')
                ->update(['status' => 'paid', 'amount_paid' => DB::raw('amount_due')]);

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

            $this->generateSchedule($loan, $effectiveDate);
            ActivityLog::record('loan.restructured', 'loan', $loan->id, [
                'term_months' => $termMonths,
                'rate' => $rate,
                'reason' => $reason,
            ]);

            return $loan->fresh(['schedules']);
        });
    }
}
