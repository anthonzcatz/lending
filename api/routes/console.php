<?php

use App\Models\Loan;
use App\Models\PromiseToPay;
use App\Services\DailyOpsDigest;
use App\Services\OpsNotifier;
use App\Services\PenaltyService;
use Carbon\Carbon;
use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

// §A5 — daily housekeeping, driven by cron `schedule:run` on shared
// hosting (see DEPLOYMENT.md §7).

// Flag loans whose oldest unpaid installment is past due.
Schedule::call(function () {
    Loan::withoutGlobalScopes()
        ->where('status', 'active')
        ->whereHas('schedules', fn ($q) => $q
            ->whereDate('due_date', '<', now()->toDateString())
            ->whereColumn('amount_paid', '<', 'amount_due'))
        ->update(['status' => 'overdue']);
})->dailyAt('06:00')->name('loans:flag-overdue');

Artisan::command('loans:accrue-penalties {--date=}', function (
    PenaltyService $penalties,
): void {
    $date = $this->option('date')
        ? Carbon::parse($this->option('date'))
        : now();
    $stats = $penalties->accrue($date);

    $this->info(sprintf(
        'Accrued %d penalty entries across %d loans (₱%s).',
        $stats['accruals'],
        $stats['loans'],
        number_format($stats['amount'], 2),
    ));
})->purpose('Accrue daily penalties for overdue loans.');

// Accrue one day after overdue statuses are refreshed. The ledger makes
// re-runs for the same date idempotent.
Schedule::command('loans:accrue-penalties')
    ->dailyAt('06:15')
    ->name('loans:accrue-penalties');

Artisan::command('notifications:due-digest {--date=}', function (
    DailyOpsDigest $digest,
): void {
    $date = $this->option('date')
        ? Carbon::parse($this->option('date'))
        : now();
    $stats = $digest->send($date);

    $this->info(sprintf(
        'Processed %d organizations; sent %d due and %d overdue digests.',
        $stats['organizations'],
        $stats['due_notifications'],
        $stats['overdue_notifications'],
    ));
})->purpose('Send daily due-installment and early-overdue digests.');

Schedule::command('notifications:due-digest')
    ->dailyAt('07:00')
    ->name('notifications:due-digest');

// Mark open promises whose promised date passed as broken, then
// notify each org once per day about newly broken promises.
Schedule::call(function () {
    $today = now()->toDateString();
    $broken = PromiseToPay::withoutGlobalScopes()
        ->where('status', 'open')
        ->whereDate('promised_date', '<', $today)
        ->get();

    foreach ($broken->groupBy('organization_id') as $orgId => $promises) {
        PromiseToPay::withoutGlobalScopes()
            ->whereIn('id', $promises->pluck('id'))
            ->update(['status' => 'broken', 'resolved_at' => now()]);

        $notifier = app(OpsNotifier::class);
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
    DB::table('notifications')
        ->whereNotNull('read_at')
        ->where('created_at', '<', now()->subDays(90))
        ->delete();
})->weekly()->name('notifications:prune');
