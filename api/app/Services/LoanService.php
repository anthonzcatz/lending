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
    /**
     * Approve + disburse a pending loan and generate its amortization
     * schedule (flat or diminishing interest).
     */
    public function approve(Loan $loan, int $approvedBy): Loan
    {
        abort_if($loan->status !== 'pending', 422, 'Loan is not pending approval.');

        $loan = DB::transaction(function () use ($loan, $approvedBy) {
            $disbursed = now()->toDateString();
            $maturity = Carbon::parse($disbursed)
                ->addMonths($loan->term_months)
                ->toDateString();

            $loan->update([
                'status' => 'active',
                'disbursed_at' => $disbursed,
                'maturity_date' => $maturity,
                'approved_by' => $approvedBy,
                'outstanding_principal' => $loan->principal,
                'outstanding_interest' => $loan->interest_amount,
            ]);

            $this->generateSchedule($loan);

            app(AccountingPoster::class)->postDisbursement($loan, $approvedBy);

            ActivityLog::record('loan.approved', Loan::class, $loan->id);
            return $loan->fresh(['schedules', 'borrower']);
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

    /**
     * Equal monthly installments. Flat: total interest spread evenly.
     * Diminishing: interest on the declining principal balance.
     */
    public function generateSchedule(Loan $loan): void
    {
        $loan->schedules()->delete();

        $months = max(1, (int) $loan->term_months);
        $principalPer = round($loan->principal / $months, 2);
        $balance = (float) $loan->principal;
        $monthlyRate = $loan->interest_rate / 100 / 12;
        $start = Carbon::parse($loan->disbursed_at ?? now());

        for ($i = 1; $i <= $months; $i++) {
            if ($loan->interest_type === 'diminishing') {
                $interest = round($balance * $monthlyRate, 2);
                $principal = $principalPer;
            } else {
                $interest = round($loan->interest_amount / $months, 2);
                $principal = $principalPer;
            }

            // Last installment absorbs rounding residue.
            if ($i === $months) {
                $principal = round($balance, 2);
            }

            LoanSchedule::create([
                'loan_id' => $loan->id,
                'installment_no' => $i,
                'due_date' => $start->copy()->addMonths($i)->toDateString(),
                'principal_due' => $principal,
                'interest_due' => $interest,
                'amount_due' => $principal + $interest,
            ]);

            $balance = round($balance - $principal, 2);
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
            ActivityLog::record('loan.settled', Loan::class, $loan->id, ['amount' => $amount]);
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

            $loan->update([
                'principal' => $principal,
                'interest_rate' => $rate,
                'interest_amount' => $interest,
                'total_payable' => $principal + $interest,
                'outstanding_principal' => $principal,
                'outstanding_interest' => $interest,
                'outstanding_penalty' => 0,
                'term_months' => $termMonths,
                'status' => 'active',
                'disbursed_at' => now()->toDateString(),
                'maturity_date' => now()->addMonths($termMonths)->toDateString(),
                'notes' => trim(($loan->notes ?? '') . "\nRestructured: {$reason}"),
            ]);

            $this->generateSchedule($loan);
            ActivityLog::record('loan.restructured', Loan::class, $loan->id, [
                'term_months' => $termMonths,
                'rate' => $rate,
                'reason' => $reason,
            ]);
            return $loan->fresh(['schedules']);
        });
    }
}
