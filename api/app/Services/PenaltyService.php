<?php

namespace App\Services;

use App\Models\Loan;
use App\Models\LoanSchedule;
use App\Models\PenaltyAccrual;
use Carbon\Carbon;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;

/**
 * Daily penalty accrual engine.
 *
 * Reads the org-configurable penalty settings (settings section
 * `penalty`: daily_rate, grace_days, cap_percent, basis) and accrues
 * one day of penalty per overdue unpaid installment — or per loan when
 * the org basis is whole-balance. The `penalty_accruals` ledger is the
 * idempotency key: re-running for the same date is a no-op.
 *
 * Waterfall interaction: accrued penalties land in
 * `loans.outstanding_penalty`, which payments already pay off first
 * (penalty → interest → principal), so no payment-flow changes.
 */
class PenaltyService
{
    /** Sentinel loan_schedule_id for whole-balance accruals. */
    public const LOAN_LEVEL = 0;

    /** Cached per-org penalty settings for the current run. */
    private array $settingsCache = [];

    /**
     * Accrue penalties for the given date across all organizations.
     *
     * @return array{loans:int, accruals:int, amount:float} run stats
     */
    public function accrue(Carbon $date): array
    {
        $stats = ['loans' => 0, 'accruals' => 0, 'amount' => 0.0];

        Loan::withoutGlobalScopes()
            ->whereIn('status', ['active', 'overdue'])
            ->orderBy('id')
            ->chunkById(100, function ($loans) use ($date, &$stats) {
                foreach ($loans as $loan) {
                    $result = $this->accrueForLoan($loan, $date);
                    $stats['accruals'] += $result['accruals'];
                    $stats['amount'] += $result['amount'];
                    if ($result['accruals'] > 0) {
                        $stats['loans']++;
                    }
                }
            });

        $stats['amount'] = round($stats['amount'], 2);

        return $stats;
    }

    /**
     * Accrue one day's penalty for a single loan. Idempotent per
     * (loan, schedule, date) via the ledger unique key.
     *
     * @return array{accruals:int, amount:float}
     */
    public function accrueForLoan(Loan $loan, Carbon $date): array
    {
        $settings = $this->penaltySettings((int) $loan->organization_id);
        $graceDays = $settings['grace_days'];
        $rate = (float) $loan->penalty_rate > 0
            ? (float) $loan->penalty_rate
            : $settings['daily_rate'];

        $totalAccrued = 0.0;
        $count = 0;

        DB::transaction(function () use ($loan, $date, $settings, $graceDays, $rate, &$totalAccrued, &$count) {
            $locked = Loan::withoutGlobalScopes()->lockForUpdate()->find($loan->id);
            if (! $locked || ! in_array($locked->status, ['active', 'overdue'])) {
                return;
            }

            $hasOverdueInstallment = $locked->schedules()
                ->whereColumn('amount_paid', '<', 'amount_due')
                ->whereDate('due_date', '<', $date->toDateString())
                ->exists();
            $delinquencyStatus = $hasOverdueInstallment ? 'overdue' : 'active';
            if ($locked->status !== $delinquencyStatus) {
                $locked->update(['status' => $delinquencyStatus]);
            }

            if ($rate <= 0) {
                return;
            }

            $cutoff = $date->copy()->subDays($graceDays)->toDateString();

            if ($settings['basis'] === 'balance') {
                $basisAmount = round(
                    (float) $locked->outstanding_principal + (float) $locked->outstanding_interest,
                    2,
                );
                if ($this->hasOverdueSchedule($locked, $cutoff) && $basisAmount > 0) {
                    [$accrued, $amount] = $this->accrueOnce(
                        $locked, null, $date, $basisAmount, $rate, $settings,
                    );
                    $count += $accrued;
                    $totalAccrued += $amount;
                }
            } else {
                $schedules = $locked->schedules()
                    ->whereColumn('amount_paid', '<', 'amount_due')
                    ->whereDate('due_date', '<', $cutoff)
                    ->orderBy('due_date')
                    ->get();

                foreach ($schedules as $schedule) {
                    $basisAmount = round((float) $schedule->amount_due - (float) $schedule->amount_paid, 2);
                    if ($basisAmount <= 0) {
                        continue;
                    }
                    [$accrued, $amount] = $this->accrueOnce(
                        $locked, $schedule, $date, $basisAmount, $rate, $settings,
                    );
                    $count += $accrued;
                    $totalAccrued += $amount;
                }
            }
        });

        return ['accruals' => $count, 'amount' => round($totalAccrued, 2)];
    }

    /**
     * Insert one ledger row (if none exists) and increment the loan's
     * outstanding_penalty, clamped by the org cap. Returns [count, amount].
     *
     * @return array{0:int,1:float}
     */
    private function accrueOnce(
        Loan $loan,
        ?LoanSchedule $schedule,
        Carbon $date,
        float $basisAmount,
        float $rate,
        array $settings,
    ): array {
        $scheduleId = $schedule?->id ?? self::LOAN_LEVEL;

        $exists = PenaltyAccrual::withoutGlobalScopes()
            ->where('loan_id', $loan->id)
            ->where('loan_schedule_id', $scheduleId)
            ->whereDate('accrual_date', $date->toDateString())
            ->exists();
        if ($exists) {
            return [0, 0.0];
        }

        $amount = round($basisAmount * ($rate / 100), 2);
        if ($amount <= 0) {
            return [0, 0.0];
        }

        // A zero cap is the explicit no-cap setting.
        if ($settings['cap_percent'] > 0) {
            $cap = round((float) $loan->principal * ($settings['cap_percent'] / 100), 2);
            $headroom = round($cap - (float) $loan->outstanding_penalty, 2);
            $amount = min($amount, max(0.0, $headroom));
        }
        if ($amount <= 0) {
            return [0, 0.0];
        }

        try {
            PenaltyAccrual::withoutGlobalScopes()->insert([
                'organization_id' => $loan->organization_id,
                'loan_id' => $loan->id,
                'loan_schedule_id' => $scheduleId,
                'accrual_date' => $date->toDateString(),
                'basis_amount' => $basisAmount,
                'rate' => $rate,
                'amount' => $amount,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        } catch (QueryException $exception) {
            if (($exception->errorInfo[0] ?? null) === '23000') {
                return [0, 0.0];
            }
            throw $exception;
        }

        $loan->outstanding_penalty = round((float) $loan->outstanding_penalty + $amount, 2);
        $loan->save();

        return [1, $amount];
    }

    private function hasOverdueSchedule(Loan $loan, string $cutoff): bool
    {
        return $loan->schedules()
            ->whereColumn('amount_paid', '<', 'amount_due')
            ->whereDate('due_date', '<', $cutoff)
            ->exists();
    }

    /**
     * Org penalty settings with defaults. Keys mirror the
     * PenaltyConfigurationPage fields: daily_rate, grace_days,
     * cap_percent, basis.
     */
    public function penaltySettings(int $organizationId): array
    {
        if (isset($this->settingsCache[$organizationId])) {
            return $this->settingsCache[$organizationId];
        }

        $row = DB::table('settings')
            ->where('organization_id', $organizationId)
            ->where('section', 'penalty')
            ->first();
        $values = $row ? (array) json_decode($row->values, true) : [];

        $basis = in_array($values['basis'] ?? null, ['installment', 'balance'], true)
            ? $values['basis']
            : 'installment';

        return $this->settingsCache[$organizationId] = [
            'daily_rate' => max(0.0, (float) ($values['daily_rate'] ?? 0.1)),
            'grace_days' => max(0, (int) ($values['grace_days'] ?? 3)),
            'cap_percent' => max(0.0, (float) ($values['cap_percent'] ?? 25)),
            'basis' => $basis,
        ];
    }
}
