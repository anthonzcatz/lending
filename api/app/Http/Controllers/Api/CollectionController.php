<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Loan;
use App\Models\LoanSchedule;
use App\Models\Payment;
use App\Models\PromiseToPay;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class CollectionController extends Controller
{
    /**
     * Collection dashboard: due today, collected today, overdue buckets.
     */
    public function dashboard()
    {
        $today = now()->toDateString();
        $branchRestriction = auth()->user()->branchRestriction();

        $dueToday = LoanSchedule::whereDate('due_date', $today)
            ->whereColumn('amount_paid', '<', 'amount_due')
            ->join('loans', 'loans.id', '=', 'loan_schedules.loan_id')
            ->where('loans.organization_id', auth()->user()->organization_id)
            ->whereIn('loans.status', ['active', 'overdue'])
            ->when(
                $branchRestriction !== null,
                fn ($query) => $query->where('loans.branch_id', $branchRestriction),
            )
            ->selectRaw('COUNT(*) as cnt, COALESCE(SUM(amount_due - amount_paid),0) as amt')
            ->first();

        $collectedToday = Payment::whereDate('paid_at', $today)
            ->where('status', 'posted')
            ->selectRaw('COUNT(*) as cnt, COALESCE(SUM(amount),0) as amt')
            ->first();

        $overdue = LoanSchedule::whereDate('due_date', '<', $today)
            ->whereColumn('amount_paid', '<', 'amount_due')
            ->join('loans', 'loans.id', '=', 'loan_schedules.loan_id')
            ->where('loans.organization_id', auth()->user()->organization_id)
            ->whereIn('loans.status', ['active', 'overdue'])
            ->when(
                $branchRestriction !== null,
                fn ($query) => $query->where('loans.branch_id', $branchRestriction),
            )
            ->selectRaw('COUNT(DISTINCT loans.id) as cnt, COALESCE(SUM(amount_due - amount_paid),0) as amt')
            ->first();

        $trend = Payment::where('status', 'posted')
            ->whereDate('paid_at', '>=', now()->subDays(30)->toDateString())
            ->selectRaw('DATE(paid_at) as label, SUM(amount) as value')
            ->groupBy('label')
            ->orderBy('label')
            ->get()
            ->map(fn ($r) => [
                'label' => Carbon::parse($r->label)->format('m/d'),
                'value' => (float) $r->value,
            ]);

        return ['data' => [
            'kpis' => [
                ['key' => 'due_today_count', 'label' => 'Due today', 'value' => (float) ($dueToday->cnt ?? 0), 'format' => 'number'],
                ['key' => 'due_today_amount', 'label' => 'Due today (₱)', 'value' => (float) ($dueToday->amt ?? 0)],
                ['key' => 'collected_today', 'label' => 'Collected today', 'value' => (float) ($collectedToday->amt ?? 0)],
                ['key' => 'overdue_accounts', 'label' => 'Overdue accounts', 'value' => (float) ($overdue->cnt ?? 0), 'format' => 'number'],
                ['key' => 'overdue_amount', 'label' => 'Overdue amount', 'value' => (float) ($overdue->amt ?? 0)],
            ],
            'charts' => [[
                'key' => 'collection_trend',
                'title' => 'Collections — last 30 days',
                'type' => 'line',
                'points' => $trend,
            ]],
            'recent_transactions' => [],
            'upcoming_collections' => [],
            'overdue_accounts' => [],
        ]];
    }

    /**
     * Promise-to-pay list for the collections workflow. Filters:
     * status=open|kept|broken (default open), due=today|overdue|upcoming.
     */
    public function promises(Request $request)
    {
        $query = PromiseToPay::query()->with(['loan', 'borrower', 'creator']);
        if (($branchRestriction = $request->user()->branchRestriction()) !== null) {
            $query->whereHas(
                'loan',
                fn ($loanQuery) => $loanQuery->where('loans.branch_id', $branchRestriction),
            );
        }

        $status = $request->string('status')->trim()->toString() ?: 'open';
        if ($status !== 'all') {
            $query->where('status', $status);
        }

        $today = now()->toDateString();
        match ($request->string('due')->trim()->toString()) {
            'today' => $query->whereDate('promised_date', $today),
            'overdue' => $query->whereDate('promised_date', '<', $today),
            'upcoming' => $query->whereDate('promised_date', '>', $today),
            default => null,
        };

        return $query->orderBy('promised_date')
            ->paginate($this->perPage($request, 20));
    }

    /**
     * Accounts due for collection (schedule-level rows).
     */
    public function due(Request $request)
    {
        $today = now()->toDateString();
        $daysOverdue = $this->daysOverdueExpression($today);
        $query = LoanSchedule::query()
            ->join('loans', 'loans.id', '=', 'loan_schedules.loan_id')
            ->join('borrowers', 'borrowers.id', '=', 'loans.borrower_id')
            ->where('loans.organization_id', $request->user()->organization_id)
            ->whereIn('loans.status', ['active', 'overdue'])
            ->when(
                $request->user()->branchRestriction() !== null,
                fn ($query) => $query->where('loans.branch_id', $request->user()->branchRestriction()),
            )
            ->whereColumn('loan_schedules.amount_paid', '<', 'loan_schedules.amount_due')
            ->select([
                'loan_schedules.id',
                'loans.id as loan_id',
                'loans.loan_no',
                'borrowers.first_name',
                'borrowers.last_name',
                DB::raw("CONCAT(borrowers.first_name, ' ', borrowers.last_name) as borrower_name"),
                'loan_schedules.due_date',
                DB::raw('(loan_schedules.amount_due - loan_schedules.amount_paid) as amount_due'),
                DB::raw("{$daysOverdue} as days_overdue"),
            ]);

        if ($search = $request->string('search')->trim()->toString()) {
            $query->where(function ($q) use ($search) {
                $q->where('loans.loan_no', 'like', "%{$search}%")
                    ->orWhere('borrowers.first_name', 'like', "%{$search}%")
                    ->orWhere('borrowers.last_name', 'like', "%{$search}%");
            });
        }
        match ($request->string('due')->toString()) {
            'today' => $query->whereDate('loan_schedules.due_date', $today),
            'this_week' => $query->whereBetween('loan_schedules.due_date', [$today, now()->addWeek()->toDateString()]),
            'overdue' => $query->whereDate('loan_schedules.due_date', '<', $today),
            default => $query->whereDate('loan_schedules.due_date', '<=', now()->addWeeks(2)->toDateString()),
        };

        return $query->orderBy('loan_schedules.due_date')
            ->paginate($this->perPage($request, 20));
    }

    /**
     * Overdue accounts grouped per loan.
     */
    public function overdue(Request $request)
    {
        $today = now()->toDateString();
        $daysOverdue = $this->daysOverdueExpression($today);
        $query = Loan::query()
            ->join('borrowers', 'borrowers.id', '=', 'loans.borrower_id')
            ->join('loan_schedules', 'loan_schedules.loan_id', '=', 'loans.id')
            ->where('loans.organization_id', $request->user()->organization_id)
            ->whereIn('loans.status', ['active', 'overdue'])
            ->when(
                $request->user()->branchRestriction() !== null,
                fn ($query) => $query->where('loans.branch_id', $request->user()->branchRestriction()),
            )
            ->whereDate('loan_schedules.due_date', '<', $today)
            ->whereColumn('loan_schedules.amount_paid', '<', 'loan_schedules.amount_due')
            ->groupBy('loans.id', 'loans.loan_no', 'borrowers.first_name', 'borrowers.last_name')
            ->select([
                'loans.id as loan_id',
                'loans.loan_no',
                DB::raw("CONCAT(borrowers.first_name, ' ', borrowers.last_name) as borrower_name"),
                DB::raw('MIN(loan_schedules.due_date) as first_overdue'),
                DB::raw("MAX({$daysOverdue}) as days_overdue"),
                DB::raw('SUM(loan_schedules.amount_due - loan_schedules.amount_paid) as overdue_amount'),
            ]);

        if ($search = $request->string('search')->trim()->toString()) {
            $query->where(function ($q) use ($search) {
                $q->where('loans.loan_no', 'like', "%{$search}%")
                    ->orWhere('borrowers.first_name', 'like', "%{$search}%")
                    ->orWhere('borrowers.last_name', 'like', "%{$search}%");
            });
        }

        return $query->orderByDesc('days_overdue')
            ->paginate($this->perPage($request, 20));
    }

    private function daysOverdueExpression(string $today): string
    {
        if (DB::getDriverName() === 'sqlite') {
            return "CASE
                WHEN julianday('{$today}') > julianday(loan_schedules.due_date)
                THEN CAST(julianday('{$today}') - julianday(loan_schedules.due_date) AS INTEGER)
                ELSE 0
            END";
        }

        return "GREATEST(0, DATEDIFF('{$today}', loan_schedules.due_date))";
    }
}
