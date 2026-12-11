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

// Prune read notifications older than 90 days.
Schedule::call(function () {
    \Illuminate\Support\Facades\DB::table('notifications')
        ->whereNotNull('read_at')
        ->where('created_at', '<', now()->subDays(90))
        ->delete();
})->weekly()->name('notifications:prune');
