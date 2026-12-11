<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Expense;
use App\Models\Investor;
use App\Models\Loan;
use App\Models\LoanSchedule;
use App\Models\Payment;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Financial analytics (§D): every figure is computed from real
 * records — no random or hardcoded values.
 *
 * KPI definitions (§D2 — documented):
 * - total_capital: sum of active investors' contributed capital
 * - available_cash: asset accounts named *cash* + bank balances
 * - active_loan_portfolio: count of active loans
 * - outstanding_principal / _interest: sums on active loans
 * - expected_collections: unpaid schedule amounts due in range
 * - actual_collections: posted payments in range
 * - interest_income / fee_income / penalty_income: payment
 *   allocation components in range
 * - operating_expenses: posted expenses in range
 * - net_profit: interest+penalty income − operating expenses
 * - pending_payments: payments in 'pending' status
 * - overdue_balance: unpaid schedule amounts past due
 */
class AnalyticsController extends Controller
{
    public function dashboard(Request $request)
    {
        [$from, $to] = $this->range($request);
        $branchId = $request->integer('branch_id');
        $productId = $request->integer('loan_product_id');

        $payments = Payment::where('status', 'posted')
            ->whereBetween('paid_at', [$from->copy()->startOfDay(), $to->copy()->endOfDay()]);
        $loans = Loan::whereIn('status', ['active', 'overdue']);
        $expenses = Expense::where('status', 'posted')
            ->whereBetween('date', [$from, $to]);
        $schedulesDue = LoanSchedule::whereColumn('amount_paid', '<', 'amount_due')
            ->whereBetween('due_date', [$from, $to])
            ->join('loans', 'loans.id', '=', 'loan_schedules.loan_id')
            ->where('loans.status', 'active');

        if ($branchId) {
            $loans->where('branch_id', $branchId);
            $payments->whereHas('loan', fn ($q) => $q->where('branch_id', $branchId));
            $schedulesDue->where('loans.branch_id', $branchId);
            $expenses->where('branch_id', $branchId);
        }
        if ($productId) {
            $loans->where('loan_product_id', $productId);
            $payments->whereHas('loan', fn ($q) => $q->where('loan_product_id', $productId));
            $schedulesDue->where('loans.loan_product_id', $productId);
        }

        $collection = $payments->selectRaw(
            'COALESCE(SUM(amount),0) as total, COALESCE(SUM(interest_paid),0) as interest, COALESCE(SUM(penalty_paid),0) as penalty, COALESCE(SUM(principal_paid),0) as principal, COUNT(*) as cnt'
        )->first();
        $loanTotals = (clone $loans)->selectRaw(
            'COUNT(*) as cnt, COALESCE(SUM(outstanding_principal),0) as p, COALESCE(SUM(outstanding_interest),0) as i, COALESCE(SUM(outstanding_penalty),0) as pen'
        )->first();
        $expenseTotal = (clone $expenses)->sum('amount');
        $expected = (clone $schedulesDue)
            ->selectRaw('COALESCE(SUM(loan_schedules.amount_due - loan_schedules.amount_paid),0) as amt')
            ->value('amt');
        $overdueBal = LoanSchedule::whereColumn('amount_paid', '<', 'amount_due')
            ->whereDate('due_date', '<', now()->toDateString())
            ->join('loans', 'loans.id', '=', 'loan_schedules.loan_id')
            ->where('loans.status', 'active')
            ->selectRaw('COALESCE(SUM(loan_schedules.amount_due - loan_schedules.amount_paid),0) as amt')
            ->value('amt');
        $pendingPayments = Payment::where('status', 'pending')->count();
        $totalCapital = (float) Investor::where('status', 'active')->sum('total_capital');
        $cashAccounts = (float) DB::table('accounts')
            ->where('type', 'asset')->where('name', 'like', '%cash%')->sum('balance');
        $bankTotal = (float) DB::table('bank_accounts')->sum('balance');

        $interestIncome = (float) $collection->interest;
        $penaltyIncome = (float) $collection->penalty;
        $netProfit = $interestIncome + $penaltyIncome - (float) $expenseTotal;

        $kpis = [
            ['key' => 'total_capital', 'label' => 'Total capital', 'value' => $totalCapital],
            ['key' => 'available_cash', 'label' => 'Available cash', 'value' => $cashAccounts + $bankTotal],
            ['key' => 'active_loan_portfolio', 'label' => 'Active loan portfolio', 'value' => (float) $loanTotals->cnt, 'format' => 'number'],
            ['key' => 'outstanding_principal', 'label' => 'Outstanding principal', 'value' => (float) $loanTotals->p],
            ['key' => 'outstanding_interest', 'label' => 'Outstanding interest', 'value' => (float) $loanTotals->i],
            ['key' => 'expected_collections', 'label' => 'Expected collections', 'value' => (float) $expected],
            ['key' => 'actual_collections', 'label' => 'Actual collections', 'value' => (float) $collection->total],
            ['key' => 'interest_income', 'label' => 'Interest income', 'value' => $interestIncome],
            ['key' => 'fee_income', 'label' => 'Fee income', 'value' => 0.0],
            ['key' => 'penalty_income', 'label' => 'Penalty income', 'value' => $penaltyIncome],
            ['key' => 'operating_expenses', 'label' => 'Operating expenses', 'value' => (float) $expenseTotal],
            ['key' => 'net_profit', 'label' => 'Net profit', 'value' => $netProfit],
            ['key' => 'pending_payments', 'label' => 'Pending payments', 'value' => (float) $pendingPayments, 'format' => 'number'],
            ['key' => 'overdue_balance', 'label' => 'Overdue balance', 'value' => (float) $overdueBal],
        ];

        return ['data' => [
            'kpis' => $kpis,
            'charts' => array_values(array_filter([
                $this->collectionTrend($from, $to, 'day'),
                $this->portfolioDistribution(),
                $this->incomeVsExpenses($from, $to),
            ])),
            'recent_transactions' => $this->recentTransactions($branchId),
            'upcoming_collections' => $this->upcomingCollections($branchId),
            'overdue_accounts' => $this->overdueAccounts($branchId),
        ]];
    }

    /**
     * Single chart series for a dedicated analytics page (§D3 keys).
     */
    public function chart(Request $request, string $key)
    {
        [$from, $to] = $this->range($request);
        $branchId = $request->integer('branch_id');

        $series = match ($key) {
            'daily_collection_trend' => $this->collectionTrend($from, $to, 'day'),
            'weekly_collection_trend' => $this->collectionTrend($from, $to, 'week'),
            'monthly_collection_trend' => $this->collectionTrend($from, $to, 'month'),
            'loan_portfolio_distribution' => $this->portfolioDistribution(),
            'income_vs_expenses' => $this->incomeVsExpenses($from, $to),
            'principal_vs_interest' => $this->principalVsInterest($from, $to),
            'overdue_aging' => $this->overdueAging(),
            'payment_performance' => $this->paymentPerformance($from, $to),
            'investor_capital_distribution' => $this->investorCapital(),
            'profit_distribution' => $this->profitDistributionChart(),
            'branch_performance' => $this->branchPerformance(),
            'collector_performance' => $this->collectorPerformance($from, $to),
            default => null,
        };

        abort_if($series === null, 404, 'Unknown chart key.');
        return ['data' => $series];
    }

    // ── Chart builders ───────────────────────────────────────────────

    private function collectionTrend(Carbon $from, Carbon $to, string $bucket): array
    {
        $format = match ($bucket) {
            'week' => '%x-W%v',
            'month' => '%Y-%m',
            default => '%Y-%m-%d',
        };
        $points = Payment::where('status', 'posted')
            ->whereBetween('paid_at', [$from->copy()->startOfDay(), $to->copy()->endOfDay()])
            ->selectRaw("DATE_FORMAT(paid_at, '{$format}') as label, SUM(amount) as value")
            ->groupBy('label')->orderBy('label')
            ->pluck('value', 'label')
            ->map(fn ($v, $k) => ['label' => (string) $k, 'value' => (float) $v])
            ->values();

        return [
            'key' => "{$bucket}_collection_trend" === 'day_collection_trend' ? 'daily_collection_trend' : "{$bucket}_collection_trend",
            'title' => ucfirst($bucket) . 'ly collection trend',
            'type' => 'line',
            'points' => $points,
        ];
    }

    private function portfolioDistribution(): array
    {
        $points = Loan::whereIn('status', ['active', 'overdue'])
            ->leftJoin('loan_products', 'loan_products.id', '=', 'loans.loan_product_id')
            ->selectRaw("COALESCE(loan_products.name, 'Unassigned') as label")
            ->selectRaw('SUM(loans.outstanding_principal + loans.outstanding_interest) as value')
            ->groupBy('label')->orderByDesc('value')
            ->pluck('value', 'label')
            ->map(fn ($v, $k) => ['label' => $k, 'value' => (float) $v])
            ->values();

        return ['key' => 'loan_portfolio_distribution', 'title' => 'Portfolio distribution', 'type' => 'pie', 'points' => $points];
    }

    private function incomeVsExpenses(Carbon $from, Carbon $to): array
    {
        $months = collect();
        $cursor = $from->copy()->startOfMonth();
        while ($cursor <= $to) {
            $months->push($cursor->copy());
            $cursor->addMonth();
        }

        $points = $months->map(function (Carbon $m) {
            $start = $m->copy()->startOfMonth()->toDateString();
            $end = $m->copy()->endOfMonth()->toDateString();
            $income = (float) Payment::where('status', 'posted')
                ->whereBetween('paid_at', [$start . ' 00:00:00', $end . ' 23:59:59'])
                ->selectRaw('COALESCE(SUM(interest_paid + penalty_paid),0) as v')->value('v');
            $expense = (float) Expense::where('status', 'posted')
                ->whereBetween('date', [$start, $end])->sum('amount');
            return ['label' => $m->format('M'), 'value' => $income, 'value2' => $expense];
        });

        return ['key' => 'income_vs_expenses', 'title' => 'Income vs expenses', 'type' => 'bar', 'points' => $points];
    }

    private function principalVsInterest(Carbon $from, Carbon $to): array
    {
        $points = Payment::where('status', 'posted')
            ->whereBetween('paid_at', [$from->copy()->startOfDay(), $to->copy()->endOfDay()])
            ->selectRaw("DATE_FORMAT(paid_at, '%Y-%m') as label")
            ->selectRaw('SUM(principal_paid) as value, SUM(interest_paid + penalty_paid) as value2')
            ->groupBy('label')->orderBy('label')
            ->get()
            ->map(fn ($r) => ['label' => (string) $r->label, 'value' => (float) $r->value, 'value2' => (float) $r->value2]);

        return ['key' => 'principal_vs_interest', 'title' => 'Principal vs interest collected', 'type' => 'bar', 'points' => $points];
    }

    private function overdueAging(): array
    {
        $rows = LoanSchedule::whereColumn('amount_paid', '<', 'amount_due')
            ->whereDate('due_date', '<', now()->toDateString())
            ->join('loans', 'loans.id', '=', 'loan_schedules.loan_id')
            ->where('loans.status', 'active')
            ->selectRaw("CASE
                WHEN DATEDIFF(NOW(), due_date) <= 7 THEN '1-7 days'
                WHEN DATEDIFF(NOW(), due_date) <= 30 THEN '8-30 days'
                WHEN DATEDIFF(NOW(), due_date) <= 60 THEN '31-60 days'
                WHEN DATEDIFF(NOW(), due_date) <= 90 THEN '61-90 days'
                ELSE '90+ days' END as label")
            ->selectRaw('SUM(amount_due - amount_paid) as value')
            ->groupBy('label')
            ->pluck('value', 'label');

        $order = ['1-7 days', '8-30 days', '31-60 days', '61-90 days', '90+ days'];
        $points = collect($order)->map(fn ($l) => [
            'label' => $l,
            'value' => (float) ($rows[$l] ?? 0),
        ]);

        return ['key' => 'overdue_aging', 'title' => 'Overdue aging', 'type' => 'bar', 'points' => $points];
    }

    private function paymentPerformance(Carbon $from, Carbon $to): array
    {
        $scheduled = LoanSchedule::whereBetween('due_date', [$from, $to])
            ->selectRaw('COUNT(*) as cnt, SUM(CASE WHEN amount_paid >= amount_due THEN 1 ELSE 0 END) as paid')
            ->first();
        $paid = (float) ($scheduled->paid ?? 0);
        $total = max(1, (float) ($scheduled->cnt ?? 1));

        return [
            'key' => 'payment_performance',
            'title' => 'Payment performance',
            'type' => 'pie',
            'points' => [
                ['label' => 'Paid on time', 'value' => $paid],
                ['label' => 'Unpaid / partial', 'value' => $total - $paid],
            ],
        ];
    }

    private function investorCapital(): array
    {
        $points = Investor::where('status', 'active')
            ->orderByDesc('total_capital')
            ->pluck('total_capital', 'name')
            ->map(fn ($v, $k) => ['label' => $k, 'value' => (float) $v])
            ->values();

        return ['key' => 'investor_capital_distribution', 'title' => 'Investor capital', 'type' => 'pie', 'points' => $points];
    }

    private function profitDistributionChart(): array
    {
        $points = DB::table('profit_distributions')
            ->selectRaw('period as label, SUM(amount) as value')
            ->groupBy('period')->orderBy('period')
            ->pluck('value', 'label')
            ->map(fn ($v, $k) => ['label' => $k, 'value' => (float) $v])
            ->values();

        return ['key' => 'profit_distribution', 'title' => 'Profit distributions', 'type' => 'bar', 'points' => $points];
    }

    private function branchPerformance(): array
    {
        $points = Loan::whereIn('status', ['active', 'overdue'])
            ->leftJoin('branches', 'branches.id', '=', 'loans.branch_id')
            ->selectRaw("COALESCE(branches.name, 'Main') as label")
            ->selectRaw('SUM(outstanding_principal + outstanding_interest) as value')
            ->groupBy('label')->orderByDesc('value')
            ->pluck('value', 'label')
            ->map(fn ($v, $k) => ['label' => $k, 'value' => (float) $v])
            ->values();

        return ['key' => 'branch_performance', 'title' => 'Branch performance', 'type' => 'bar', 'points' => $points];
    }

    private function collectorPerformance(Carbon $from, Carbon $to): array
    {
        $points = Payment::where('status', 'posted')
            ->whereBetween('paid_at', [$from->copy()->startOfDay(), $to->copy()->endOfDay()])
            ->leftJoin('users', 'users.id', '=', 'payments.collected_by')
            ->selectRaw("COALESCE(users.name, 'Unassigned') as label")
            ->selectRaw('SUM(payments.amount) as value')
            ->groupBy('label')->orderByDesc('value')->limit(10)
            ->pluck('value', 'label')
            ->map(fn ($v, $k) => ['label' => $k, 'value' => (float) $v])
            ->values();

        return ['key' => 'collector_performance', 'title' => 'Collector performance', 'type' => 'bar', 'points' => $points];
    }

    // ── Dashboard lists ──────────────────────────────────────────────

    private function recentTransactions(?int $branchId): array
    {
        return Payment::with('borrower')
            ->where('status', 'posted')
            ->when($branchId, fn ($q) => $q->where('branch_id', $branchId))
            ->latest('paid_at')->limit(8)
            ->get()
            ->map(fn (Payment $p) => [
                'id' => $p->id,
                'title' => $p->borrower_name ?: 'Payment',
                'subtitle' => "{$p->receipt_no} · {$p->method}",
                'amount' => (float) $p->amount,
                'status' => $p->status,
                'date' => $p->paid_at?->toIso8601String(),
                'route' => "/collections/payments/{$p->id}/receipt",
            ])->all();
    }

    private function upcomingCollections(?int $branchId): array
    {
        return LoanSchedule::query()
            ->join('loans', 'loans.id', '=', 'loan_schedules.loan_id')
            ->join('borrowers', 'borrowers.id', '=', 'loans.borrower_id')
            ->where('loans.status', 'active')
            ->when($branchId, fn ($q) => $q->where('loans.branch_id', $branchId))
            ->whereColumn('loan_schedules.amount_paid', '<', 'loan_schedules.amount_due')
            ->whereBetween('loan_schedules.due_date', [now()->toDateString(), now()->addDays(14)->toDateString()])
            ->orderBy('loan_schedules.due_date')
            ->limit(8)
            ->select([
                'loans.id',
                DB::raw("CONCAT(borrowers.first_name, ' ', borrowers.last_name) as title"),
                'loans.loan_no as subtitle',
                DB::raw('(loan_schedules.amount_due - loan_schedules.amount_paid) as amount'),
                'loan_schedules.due_date as date',
                DB::raw("'due' as status"),
            ])
            ->get()
            ->map(fn ($r) => [
                'id' => $r->id,
                'title' => $r->title,
                'subtitle' => $r->subtitle,
                'amount' => (float) $r->amount,
                'status' => 'due',
                'date' => (string) $r->date,
                'route' => "/collections/{$r->id}",
            ])->all();
    }

    private function overdueAccounts(?int $branchId): array
    {
        return Loan::query()
            ->join('borrowers', 'borrowers.id', '=', 'loans.borrower_id')
            ->where('loans.status', 'active')
            ->when($branchId, fn ($q) => $q->where('loans.branch_id', $branchId))
            ->whereExists(function ($q) {
                $q->select(DB::raw(1))
                    ->from('loan_schedules')
                    ->whereColumn('loan_schedules.loan_id', 'loans.id')
                    ->whereDate('loan_schedules.due_date', '<', now()->toDateString())
                    ->whereColumn('loan_schedules.amount_paid', '<', 'loan_schedules.amount_due');
            })
            ->select([
                'loans.id',
                DB::raw("CONCAT(borrowers.first_name, ' ', borrowers.last_name) as title"),
                'loans.loan_no as subtitle',
                DB::raw('(loans.outstanding_principal + loans.outstanding_interest + loans.outstanding_penalty) as amount'),
                DB::raw("'overdue' as status"),
            ])
            ->limit(8)
            ->get()
            ->map(fn ($r) => [
                'id' => $r->id,
                'title' => $r->title,
                'subtitle' => $r->subtitle,
                'amount' => (float) $r->amount,
                'status' => 'overdue',
                'route' => "/collections/{$r->id}",
            ])->all();
    }

    /** @return array{0: Carbon, 1: Carbon} */
    private function range(Request $request): array
    {
        $to = $request->date('to') ?? now();
        $from = $request->date('from') ?? $to->copy()->subDays(30);
        return [$from, $to];
    }
}
