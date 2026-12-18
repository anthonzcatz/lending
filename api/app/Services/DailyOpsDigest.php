<?php

namespace App\Services;

use App\Models\Branch;
use App\Models\Loan;
use App\Models\LoanSchedule;
use App\Models\Organization;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Daily operational digest — summarizes today's due installments and
 * fresh overdue accounts per collection branch. Deduplication is keyed
 * by type+date+scope in the notification JSON so a crashed cron can be
 * safely re-run without spamming users, while separate branches still
 * receive their own correctly scoped digest.
 */
class DailyOpsDigest
{
    /**
     * @return array{organizations:int, due_notifications:int, overdue_notifications:int}
     */
    public function send(Carbon $date): array
    {
        $stats = [
            'organizations' => 0,
            'due_notifications' => 0,
            'overdue_notifications' => 0,
        ];
        $dateString = $date->toDateString();
        $overdueCutoff = $date->copy()->subDays(3)->toDateString();

        foreach (Organization::query()->orderBy('id')->cursor() as $organization) {
            $stats['organizations']++;
            $branchIds = Branch::withoutGlobalScopes()
                ->where('organization_id', $organization->id)
                ->orderBy('id')
                ->pluck('id')
                ->map(fn ($id): int => (int) $id)
                ->values()
                ->all();
            $scopes = array_merge([null], $branchIds);

            foreach ($scopes as $branchId) {
                $scopeKey = $branchId === null ? 'org' : "branch:{$branchId}";
                $loansInScope = Loan::withoutGlobalScopes()
                    ->where('organization_id', $organization->id)
                    ->whereIn('status', ['active', 'overdue'])
                    ->when(
                        $branchId !== null,
                        fn ($query) => $query->where('branch_id', $branchId),
                    );

                $loanIds = (clone $loansInScope)->select('id');
                $dueToday = LoanSchedule::withoutGlobalScopes()
                    ->whereIn('loan_id', $loanIds)
                    ->whereColumn('amount_paid', '<', 'amount_due')
                    ->whereDate('due_date', $dateString);
                $dueCount = (clone $dueToday)->count();
                $dueAmount = (float) ((clone $dueToday)
                    ->selectRaw('COALESCE(SUM(amount_due - amount_paid), 0) as total')
                    ->value('total') ?? 0);

                $oldestUnpaidSchedule = DB::table('loan_schedules')
                    ->select('loan_id')
                    ->selectRaw('MIN(due_date) as oldest_due')
                    ->whereRaw('amount_paid < amount_due')
                    ->groupBy('loan_id');
                $overdueLoans = Loan::withoutGlobalScopes()
                    ->joinSub(
                        $oldestUnpaidSchedule,
                        'oldest_unpaid_schedule',
                        'oldest_unpaid_schedule.loan_id',
                        '=',
                        'loans.id',
                    )
                    ->where('loans.organization_id', $organization->id)
                    ->whereIn('loans.status', ['active', 'overdue'])
                    ->when(
                        $branchId !== null,
                        fn ($query) => $query->where('loans.branch_id', $branchId),
                    )
                    ->whereDate('oldest_unpaid_schedule.oldest_due', '>=', $overdueCutoff)
                    ->whereDate('oldest_unpaid_schedule.oldest_due', '<', $dateString)
                    ->get([
                        'loans.id',
                        'loans.outstanding_principal',
                        'loans.outstanding_interest',
                        'loans.outstanding_penalty',
                    ]);
                $overdueCount = $overdueLoans->count();
                $overdueBalance = round($overdueLoans->sum(
                    fn (Loan $loan): float => (float) $loan->outstanding_principal
                        + (float) $loan->outstanding_interest
                        + (float) $loan->outstanding_penalty,
                ), 2);

                if (
                    $dueCount > 0
                    && ! app(OpsNotifier::class)->alreadySentToday(
                        'due_reminder',
                        (int) $organization->id,
                        $dateString,
                        $scopeKey,
                    )
                ) {
                    app(OpsNotifier::class)->notifyOrg(
                        (int) $organization->id,
                        'due_reminder',
                        'Collections due today',
                        sprintf(
                            '%d installment%s due today totaling ₱%s.',
                            $dueCount,
                            $dueCount === 1 ? ' is' : 's are',
                            number_format($dueAmount, 2),
                        ),
                        extra: [
                            'date' => $dateString,
                            'digest_scope' => $scopeKey,
                        ],
                        branchId: $branchId,
                        permission: 'collections.view',
                        includeUnrestricted: $branchId === null,
                    );
                    $stats['due_notifications']++;
                }

                if (
                    $overdueCount > 0
                    && ! app(OpsNotifier::class)->alreadySentToday(
                        'overdue_alert',
                        (int) $organization->id,
                        $dateString,
                        $scopeKey,
                    )
                ) {
                    app(OpsNotifier::class)->notifyOrg(
                        (int) $organization->id,
                        'overdue_alert',
                        'Overdue loans',
                        sprintf(
                            '%d loan%s overdue by up to 3 days; outstanding balance ₱%s.',
                            $overdueCount,
                            $overdueCount === 1 ? '' : 's',
                            number_format($overdueBalance, 2),
                        ),
                        extra: [
                            'date' => $dateString,
                            'digest_scope' => $scopeKey,
                        ],
                        branchId: $branchId,
                        permission: 'collections.view',
                        includeUnrestricted: $branchId === null,
                    );
                    $stats['overdue_notifications']++;
                }
            }
        }

        return $stats;
    }
}
