<?php

use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

// §A5 — daily housekeeping, driven by cron `schedule:run` on shared
// hosting (see DEPLOYMENT.md §7).

// Flag loans whose oldest unpaid installment is past due.
Schedule::call(function () {
    \App\Models\Loan::withoutGlobalScopes()
        ->where('status', 'active')
        ->whereHas('schedules', fn ($q) => $q
            ->whereDate('due_date', '<', now()->toDateString())
            ->whereColumn('amount_paid', '<', 'amount_due'))
        ->update(['status' => 'overdue']);
})->dailyAt('06:00')->name('loans:flag-overdue');

// Accrue one day of penalty on overdue balances. Idempotent — the
// penalty_accruals ledger keys each (loan, schedule, day).
Schedule::call(function () {
    $stats = app(\App\Services\PenaltyService::class)->accrue(now());
    \Illuminate\Support\Facades\Log::info('loans:accrue-penalties', $stats);
})->dailyAt('06:15')->name('loans:accrue-penalties');

// Morning collections digest: one notification per org summarizing
// installments due today and overdue loans. Deduped per day so a
// re-run never double-notifies.
Schedule::call(function () {
    $notifier = app(\App\Services\OpsNotifier::class);
    $today = now()->toDateString();

    \App\Models\Organization::query()->each(function ($org) use ($notifier, $today) {
        $base = \App\Models\LoanSchedule::withoutGlobalScopes()
            ->whereHas('loan', fn ($q) => $q
                ->withoutGlobalScopes()
                ->where('organization_id', $org->id)
                ->whereIn('status', ['active', 'overdue']))
            ->whereColumn('amount_paid', '<', 'amount_due');

        $dueToday = (clone $base)->whereDate('due_date', $today);
        $dueCount = $dueToday->count();
        $dueAmount = (clone $base)->whereDate('due_date', $today)
            ->selectRaw('COALESCE(SUM(amount_due - amount_paid), 0) as total')
            ->value('total') ?? 0;

        $overdueCount = (clone $base)->whereDate('due_date', '<', $today)
            ->distinct()->count('loan_id');

        if ($dueCount === 0 && $overdueCount === 0) {
            return;
        }

        if ($dueCount > 0 && ! $notifier->alreadySentToday('due_reminder', $org->id)) {
            $notifier->notifyOrg(
                $org->id,
                'due_reminder',
                'Collections due today',
                sprintf(
                    '%d installment%s due today totaling ₱%s.',
                    $dueCount,
                    $dueCount === 1 ? ' is' : 's are',
                    number_format((float) $dueAmount, 2),
                ),
                extra: ['date' => $today],
            );
        }

        if ($overdueCount > 0 && ! $notifier->alreadySentToday('overdue_alert', $org->id)) {
            $notifier->notifyOrg(
                $org->id,
                'overdue_alert',
                'Overdue loans',
                sprintf(
                    '%d loan%s past due. Review the collections dashboard.',
                    $overdueCount,
                    $overdueCount === 1 ? ' is' : 's are',
                ),
                extra: ['date' => $today],
            );
        }
    });
})->dailyAt('07:00')->name('notifications:due-digest');

// Mark open promises whose promised date passed as broken, then
// notify each org once per day about newly broken promises.
Schedule::call(function () {
    $today = now()->toDateString();
    $broken = \App\Models\PromiseToPay::withoutGlobalScopes()
        ->where('status', 'open')
        ->whereDate('promised_date', '<', $today)
        ->get();

    foreach ($broken->groupBy('organization_id') as $orgId => $promises) {
        \App\Models\PromiseToPay::withoutGlobalScopes()
            ->whereIn('id', $promises->pluck('id'))
            ->update(['status' => 'broken', 'resolved_at' => now()]);

        $notifier = app(\App\Services\OpsNotifier::class);
        if (! $notifier->alreadySentToday('promise_broken', (int) $orgId)) {
            $notifier->notifyOrg(
                (int) $orgId,
                'promise_broken',
                'Broken promises to pay',
                sprintf(
                    '%d promise%s to pay passed without payment. Follow up in collections.',
                    $promises->count(),
                    $promises->count() === 1 ? '' : 's',
                ),
                extra: ['date' => $today],
            );
        }
    }
})->dailyAt('07:10')->name('promises:mark-broken');

// Prune read notifications older than 90 days.
Schedule::call(function () {
    \Illuminate\Support\Facades\DB::table('notifications')
        ->whereNotNull('read_at')
        ->where('created_at', '<', now()->subDays(90))
        ->delete();
})->weekly()->name('notifications:prune');
