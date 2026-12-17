<?php

namespace App\Services;

use App\Models\Loan;
use Carbon\Carbon;
use Illuminate\Validation\ValidationException;

class RepaymentScheduleService
{
    /**
     * Build calendar dates and cent-exact allocations for a loan.
     *
     * The loan's term remains a duration in months. Frequency changes
     * the number of installments, not the amount quoted to the borrower.
     *
     * @return array{
     *     first_payment_date:string,
     *     maturity_date:string,
     *     installments:list<array{
     *         due_date:string,
     *         principal_due:float,
     *         interest_due:float,
     *         amount_due:float
     *     }>
     * }
     */
    public function build(Loan $loan, Carbon $releaseDate): array
    {
        $releaseDate = $releaseDate->copy()->startOfDay();
        $frequency = $this->normalizeFrequency($loan->repayment_frequency);
        $requestedFirstDate = $loan->first_payment_date
            ? Carbon::parse($loan->first_payment_date)
            : null;
        $firstPaymentDate = $this->resolveFirstPaymentDate(
            $releaseDate,
            $frequency,
            $loan->repayment_day_of_month
                ? (int) $loan->repayment_day_of_month
                : null,
            $requestedFirstDate,
        );
        $dates = $this->dueDates(
            $releaseDate,
            $firstPaymentDate,
            $frequency,
            max(1, (int) $loan->term_months),
            $loan->repayment_day_of_month
                ? (int) $loan->repayment_day_of_month
                : null,
        );

        $principal = round((float) $loan->principal, 2);
        $principalAmounts = $this->allocateAmount(
            $principal,
            array_fill(0, count($dates), 1.0),
        );
        $weights = [];
        $remainingPrincipal = $principal;
        $previousDate = $releaseDate;

        // Keep the quoted total unchanged while allocating reducing-balance
        // interest by each period's outstanding principal and elapsed days.
        foreach ($dates as $index => $date) {
            $elapsedDays = max(1, $previousDate->diffInDays($date));
            $weights[] = $loan->interest_type === 'diminishing'
                ? max(0.0, $remainingPrincipal) * $elapsedDays
                : 1.0;
            $remainingPrincipal = round(
                $remainingPrincipal - $principalAmounts[$index],
                2,
            );
            $previousDate = $date;
        }

        $interestAmounts = $this->allocateAmount(
            (float) $loan->interest_amount,
            $weights,
        );
        $installments = [];

        foreach ($dates as $index => $date) {
            $principalDue = $principalAmounts[$index];
            $interestDue = $interestAmounts[$index];
            $installments[] = [
                'due_date' => $date->toDateString(),
                'principal_due' => $principalDue,
                'interest_due' => $interestDue,
                'amount_due' => round($principalDue + $interestDue, 2),
            ];
        }

        return [
            'first_payment_date' => $dates[0]->toDateString(),
            'maturity_date' => $dates[count($dates) - 1]->toDateString(),
            'installments' => $installments,
        ];
    }

    public function normalizeFrequency(?string $frequency): string
    {
        $frequency ??= 'monthly';

        if (! in_array($frequency, ['weekly', 'every_15_days', 'monthly'], true)) {
            throw ValidationException::withMessages([
                'repayment_frequency' => 'Choose weekly, every 15 days, or monthly.',
            ]);
        }

        return $frequency;
    }

    public function defaultFirstPaymentDate(
        Carbon $releaseDate,
        string $frequency,
        ?int $monthlyDay = null,
    ): Carbon {
        return $this->nextDateAfterRelease(
            $releaseDate,
            $frequency,
            $monthlyDay,
        );
    }

    public function nextDateAfterRelease(
        Carbon $releaseDate,
        string $frequency,
        ?int $monthlyDay = null,
        ?Carbon $anchorDate = null,
    ): Carbon {
        $releaseDate = $releaseDate->copy()->startOfDay();
        $frequency = $this->normalizeFrequency($frequency);

        if ($frequency === 'monthly') {
            $day = $monthlyDay ?? $anchorDate?->day ?? $releaseDate->day;

            return $this->nextMonthlyDateAfter($releaseDate, $day);
        }

        if ($anchorDate === null) {
            return $frequency === 'weekly'
                ? $releaseDate->copy()->addWeek()
                : $releaseDate->copy()->addDays(15);
        }

        $anchorDate = $anchorDate->copy()->startOfDay();
        if ($anchorDate->greaterThan($releaseDate)) {
            return $anchorDate;
        }

        $intervalDays = $frequency === 'weekly' ? 7 : 15;
        $elapsedDays = (int) $anchorDate->diffInDays($releaseDate);
        $periods = intdiv($elapsedDays, $intervalDays) + 1;

        return $anchorDate->addDays($periods * $intervalDays);
    }

    public function resolveFirstPaymentDate(
        Carbon $releaseDate,
        string $frequency,
        ?int $monthlyDay = null,
        ?Carbon $requestedDate = null,
    ): Carbon {
        $releaseDate = $releaseDate->copy()->startOfDay();
        $frequency = $this->normalizeFrequency($frequency);

        if ($frequency === 'monthly') {
            $day = $monthlyDay ?? $requestedDate?->day ?? $releaseDate->day;
            $this->validateMonthlyDay($day);

            if ($requestedDate !== null) {
                $firstPaymentDate = $requestedDate->copy()->startOfDay();
                if ($firstPaymentDate->lessThanOrEqualTo($releaseDate)) {
                    throw ValidationException::withMessages([
                        'first_payment_date' => 'The first payment must be after the release date.',
                    ]);
                }

                return $firstPaymentDate;
            }

            return $this->nextMonthlyDateAfter($releaseDate, $day);
        }

        $firstPaymentDate = $requestedDate?->copy()->startOfDay()
            ?? $this->defaultFirstPaymentDate($releaseDate, $frequency);

        if ($firstPaymentDate->lessThanOrEqualTo($releaseDate)) {
            throw ValidationException::withMessages([
                'first_payment_date' => 'The first payment must be after the release date.',
            ]);
        }

        return $firstPaymentDate;
    }

    /**
     * @return list<Carbon>
     */
    private function dueDates(
        Carbon $releaseDate,
        Carbon $firstPaymentDate,
        string $frequency,
        int $termMonths,
        ?int $monthlyDay,
    ): array {
        $termEnd = $releaseDate->copy()->addMonthsNoOverflow($termMonths);

        if ($firstPaymentDate->lessThanOrEqualTo($releaseDate)) {
            throw ValidationException::withMessages([
                'first_payment_date' => 'The first payment must be after the release date.',
            ]);
        }

        if ($firstPaymentDate->greaterThan($termEnd)) {
            throw ValidationException::withMessages([
                'first_payment_date' => 'The first payment must fall within the loan term.',
            ]);
        }

        $dates = [];
        for ($index = 0; $index < 1200; $index++) {
            $date = match ($frequency) {
                'weekly' => $firstPaymentDate->copy()->addWeeks($index),
                'every_15_days' => $firstPaymentDate->copy()->addDays(15 * $index),
                'monthly' => $index === 0
                    ? $firstPaymentDate->copy()
                    : $this->monthlyDateAtOffset(
                        $firstPaymentDate,
                        $monthlyDay ?? $firstPaymentDate->day,
                        $index,
                    ),
            };

            if ($date->greaterThan($termEnd)) {
                break;
            }

            $dates[] = $date;
        }

        if ($dates === []) {
            throw ValidationException::withMessages([
                'first_payment_date' => 'The schedule must contain at least one payment within the loan term.',
            ]);
        }

        return $dates;
    }

    private function nextMonthlyDateAfter(Carbon $releaseDate, int $day): Carbon
    {
        $this->validateMonthlyDay($day);
        $month = $releaseDate->copy()->startOfMonth();

        for ($offset = 0; $offset < 2; $offset++) {
            $candidate = $this->monthlyDateAtOffset($month, $day, $offset);
            if ($candidate->greaterThan($releaseDate)) {
                return $candidate;
            }
        }

        return $this->monthlyDateAtOffset($month, $day, 2);
    }

    private function monthlyDateAtOffset(
        Carbon $anchorDate,
        int $day,
        int $monthOffset,
    ): Carbon {
        $month = $anchorDate->copy()
            ->startOfMonth()
            ->addMonthsNoOverflow($monthOffset);

        return $month->day(min($day, $month->daysInMonth));
    }

    private function validateMonthlyDay(int $day): void
    {
        if ($day < 1 || $day > 31) {
            throw ValidationException::withMessages([
                'repayment_day_of_month' => 'Choose a monthly payment day from 1 to 31.',
            ]);
        }
    }

    /**
     * Allocate currency by integer cents so all schedule rows add up
     * exactly to the contract amount after rounding.
     *
     * @param  list<float>  $weights
     * @return list<float>
     */
    private function allocateAmount(float $amount, array $weights): array
    {
        $totalCents = (int) round($amount * 100);
        $weightTotal = array_sum($weights);
        if ($weightTotal <= 0) {
            $weights = array_fill(0, count($weights), 1.0);
            $weightTotal = (float) count($weights);
        }

        $cents = [];
        $remainders = [];
        $allocatedCents = 0;
        foreach ($weights as $index => $weight) {
            $exactCents = $totalCents * $weight / $weightTotal;
            $wholeCents = (int) floor($exactCents);
            $cents[] = $wholeCents;
            $remainders[$index] = $exactCents - $wholeCents;
            $allocatedCents += $wholeCents;
        }

        $indices = array_keys($weights);
        usort($indices, function (int $left, int $right) use ($remainders): int {
            $fractionOrder = $remainders[$right] <=> $remainders[$left];

            return $fractionOrder !== 0 ? $fractionOrder : $left <=> $right;
        });

        $remainingCents = $totalCents - $allocatedCents;
        for ($index = 0; $index < $remainingCents; $index++) {
            $cents[$indices[$index]]++;
        }

        return array_map(
            static fn (int $value): float => $value / 100,
            $cents,
        );
    }
}
