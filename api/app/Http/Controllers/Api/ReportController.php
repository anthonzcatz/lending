<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Branch;
use App\Models\Expense;
use App\Models\Investor;
use App\Models\Loan;
use App\Models\Payment;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Pagination\LengthAwarePaginator;
use Illuminate\Support\Facades\DB;

/**
 * Report data endpoints (§D4): summary totals + paginated detail
 * rows generated from authoritative financial records.
 * Export to PDF/Excel is prepared server-side — the data shape here
 * is identical for on-screen and exported output.
 */
class ReportController extends Controller
{
    public function run(Request $request, string $type)
    {
        $from = $request->date('from') ?? now()->subDays(30);
        $to = $request->date('to') ?? now();
        $branchId = $this->scopedBranchId($request);

        if ($type === 'investors') {
            $this->requireUnrestrictedBranch($request, 'Investor reports');
        }

        return match ($type) {
            'loans' => $this->loansReport($from, $to, $branchId),
            'collections' => $this->collectionsReport($from, $to, $branchId),
            'investors' => $this->investorsReport($from, $to),
            'financial' => $this->financialReport($from, $to, $branchId),
            'profitability' => $this->profitabilityReport($from, $to, $branchId),
            'par' => $this->parReport($branchId),
            default => abort(404, 'Unknown report type.'),
        };
    }

    private function scopedBranchId(Request $request): ?int
    {
        $restriction = $request->user()->branchRestriction();
        if ($restriction !== null) {
            return $restriction;
        }

        $branchId = $request->integer('branch_id') ?: null;
        if ($branchId !== null) {
            abort_unless(
                Branch::query()->whereKey($branchId)->exists(),
                422,
                'Invalid branch filter.',
            );
        }

        return $branchId;
    }

    /**
     * Portfolio at Risk — the standard lending-industry health metric.
     * PAR-X = outstanding principal of loans with any installment
     * unpaid X+ days past due / total outstanding principal.
     * Days past due is measured from the oldest unpaid installment.
     */
    private function parReport(?int $branchId)
    {
        $today = now()->toDateString();

        $loans = Loan::with('borrower')
            ->whereIn('status', ['active', 'overdue'])
            ->when($branchId, fn ($q) => $q->where('branch_id', $branchId))
            ->get();

        $totalPrincipal = (float) $loans->sum('outstanding_principal');

        $rows = [];
        $buckets = ['current' => 0.0, '1-30' => 0.0, '31-60' => 0.0, '61-90' => 0.0, '90+' => 0.0];
        $par30 = 0.0;
        $par60 = 0.0;
        $par90 = 0.0;

        foreach ($loans as $loan) {
            $oldestUnpaid = $loan->schedules()
                ->whereColumn('amount_paid', '<', 'amount_due')
                ->whereDate('due_date', '<', $today)
                ->min('due_date');

            $dpd = $oldestUnpaid
                ? (int) abs(Carbon::parse($oldestUnpaid)->diffInDays(now()))
                : 0;

            $bucket = match (true) {
                $dpd === 0 => 'current',
                $dpd <= 30 => '1-30',
                $dpd <= 60 => '31-60',
                $dpd <= 90 => '61-90',
                default => '90+',
            };

            $principal = (float) $loan->outstanding_principal;
            $buckets[$bucket] += $principal;
            if ($dpd >= 30) {
                $par30 += $principal;
            }
            if ($dpd >= 60) {
                $par60 += $principal;
            }
            if ($dpd >= 90) {
                $par90 += $principal;
            }

            $rows[] = [
                'loan_no' => $loan->loan_no,
                'borrower' => $loan->borrower_name,
                'outstanding_principal' => $principal,
                'days_past_due' => $dpd,
                'bucket' => $bucket,
                'status' => $loan->status,
            ];
        }

        usort($rows, fn ($a, $b) => $b['days_past_due'] <=> $a['days_past_due']);

        $pct = fn (float $part) => $totalPrincipal > 0 ? round($part / $totalPrincipal * 100, 2) : 0.0;

        return ['data' => [
            'summary' => [
                'Total outstanding principal' => $totalPrincipal,
                'PAR 30' => $par30,
                'PAR 30 %' => $pct($par30),
                'PAR 60' => $par60,
                'PAR 60 %' => $pct($par60),
                'PAR 90' => $par90,
                'PAR 90 %' => $pct($par90),
            ],
            'buckets' => collect($buckets)->map(fn ($v, $k) => ['bucket' => $k, 'principal' => round($v, 2)])->values(),
            'rows' => $rows,
        ]];
    }

    private function loansReport($from, $to, ?int $branchId)
    {
        $rows = Loan::with('borrower')
            ->when($branchId, fn ($q) => $q->where('branch_id', $branchId))
            ->whereBetween('created_at', [$from->copy()->startOfDay(), $to->copy()->endOfDay()])
            ->latest()
            ->paginate(20)
            ->through(fn (Loan $l) => [
                'loan_no' => $l->loan_no,
                'borrower' => $l->borrower_name,
                'product' => $l->product_name,
                'principal' => (float) $l->principal,
                'interest' => (float) $l->interest_amount,
                'total_payable' => (float) $l->total_payable,
                'outstanding' => (float) ($l->outstanding_principal + $l->outstanding_interest + $l->outstanding_penalty),
                'status' => $l->status,
            ]);

        $summary = [
            'Total disbursed' => (float) Loan::whereIn('status', ['active', 'overdue', 'settled', 'written_off'])
                ->whereNotNull('disbursed_at')
                ->whereBetween('disbursed_at', [$from->copy()->startOfDay(), $to->copy()->endOfDay()])
                ->when($branchId, fn ($query) => $query->where('branch_id', $branchId))
                ->sum('principal'),
            'Active loans' => Loan::whereIn('status', ['active', 'overdue'])
                ->when($branchId, fn ($query) => $query->where('branch_id', $branchId))
                ->count(),
            'Total outstanding' => (float) Loan::whereIn('status', ['active', 'overdue'])
                ->when($branchId, fn ($query) => $query->where('branch_id', $branchId))
                ->selectRaw('COALESCE(SUM(outstanding_principal + outstanding_interest + outstanding_penalty),0) as t')
                ->value('t'),
        ];

        return ['data' => ['summary' => $summary, 'rows' => $rows]];
    }

    private function collectionsReport($from, $to, ?int $branchId)
    {
        $rows = Payment::with(['borrower', 'loan'])
            ->where('status', 'posted')
            ->when($branchId, fn ($q) => $q->where('branch_id', $branchId))
            ->whereBetween('paid_at', [$from->copy()->startOfDay(), $to->copy()->endOfDay()])
            ->latest('paid_at')
            ->paginate(20)
            ->through(fn (Payment $p) => [
                'receipt_no' => $p->receipt_no,
                'date' => $p->paid_at?->toDateString(),
                'borrower' => $p->borrower_name,
                'loan_no' => $p->loan_no,
                'method' => $p->method,
                'amount' => (float) $p->amount,
                'principal' => (float) $p->principal_paid,
                'interest' => (float) $p->interest_paid,
                'penalty' => (float) $p->penalty_paid,
            ]);

        $postedPayments = fn () => Payment::where('status', 'posted')
            ->whereBetween('paid_at', [$from->copy()->startOfDay(), $to->copy()->endOfDay()])
            ->when($branchId, fn ($query) => $query->where('branch_id', $branchId));

        $summary = [
            'Total collected' => (float) $postedPayments()->sum('amount'),
            'Payments count' => $postedPayments()->count(),
            'Interest collected' => (float) $postedPayments()->sum('interest_paid'),
            'Penalties collected' => (float) $postedPayments()->sum('penalty_paid'),
        ];

        return ['data' => ['summary' => $summary, 'rows' => $rows]];
    }

    private function investorsReport($from, $to)
    {
        $rows = Investor::where('status', 'active')->orderBy('name')
            ->paginate(20)
            ->through(fn (Investor $i) => [
                'name' => $i->name,
                'total_capital' => (float) $i->total_capital,
                'share_percent' => (float) $i->share_percent,
                'profit_earned' => (float) $i->profit_earned,
            ]);

        $summary = [
            'Total capital' => (float) Investor::where('status', 'active')->sum('total_capital'),
            'Active investors' => Investor::where('status', 'active')->count(),
            'Profit distributed' => (float) DB::table('profit_distributions')
                ->where('organization_id', auth()->user()->organization_id)
                ->whereBetween('distributed_at', [$from->copy()->startOfDay(), $to->copy()->endOfDay()])
                ->sum('amount'),
        ];

        return ['data' => ['summary' => $summary, 'rows' => $rows]];
    }

    private function financialReport($from, $to, ?int $branchId)
    {
        $income = (float) Payment::where('status', 'posted')
            ->when($branchId, fn ($query) => $query->where('branch_id', $branchId))
            ->whereBetween('paid_at', [$from->copy()->startOfDay(), $to->copy()->endOfDay()])
            ->selectRaw('COALESCE(SUM(interest_paid + penalty_paid),0) as v')->value('v');
        $expenses = Expense::where('status', 'posted')
            ->when($branchId, fn ($q) => $q->where('branch_id', $branchId))
            ->whereBetween('date', [$from, $to])
            ->selectRaw('category, SUM(amount) as total')
            ->groupBy('category')->pluck('total', 'category');

        $rows = new LengthAwarePaginator(
            $expenses->map(fn ($v, $k) => [
                'category' => $k, 'amount' => (float) $v,
            ])->values(),
            $expenses->count(),
            20,
            1,
        );

        $summary = [
            'Income (interest+penalty)' => $income,
            'Total expenses' => (float) $expenses->sum(),
            'Net profit' => $income - (float) $expenses->sum(),
        ];

        return ['data' => ['summary' => $summary, 'rows' => $rows]];
    }

    private function profitabilityReport($from, $to, ?int $branchId)
    {
        $perProduct = Loan::when($branchId, fn ($query) => $query->where('loans.branch_id', $branchId))
            ->leftJoin('loan_products', 'loan_products.id', '=', 'loans.loan_product_id')
            ->whereIn('loans.status', ['active', 'overdue', 'settled', 'written_off'])
            ->whereNotNull('loans.disbursed_at')
            ->whereBetween('loans.disbursed_at', [$from->copy()->startOfDay(), $to->copy()->endOfDay()])
            ->selectRaw("COALESCE(loan_products.name,'Unassigned') as product")
            ->selectRaw('COUNT(*) as loans_count')
            ->selectRaw('SUM(loans.principal) as disbursed')
            ->selectRaw('SUM(loans.interest_amount) as expected_interest')
            ->groupBy('product')
            ->paginate(20)
            ->through(fn ($r) => [
                'product' => $r->product,
                'loans_count' => (int) $r->loans_count,
                'disbursed' => (float) $r->disbursed,
                'expected_interest' => (float) $r->expected_interest,
            ]);

        $portfolio = Loan::when($branchId, fn ($query) => $query->where('branch_id', $branchId))
            ->whereIn('status', ['active', 'overdue', 'settled', 'written_off'])
            ->whereNotNull('disbursed_at')
            ->whereBetween('disbursed_at', [$from->copy()->startOfDay(), $to->copy()->endOfDay()]);
        $summary = [
            'Total disbursed' => (float) (clone $portfolio)->sum('principal'),
            'Total expected interest' => (float) (clone $portfolio)->sum('interest_amount'),
            'Portfolio size' => (clone $portfolio)->count(),
        ];

        return ['data' => ['summary' => $summary, 'rows' => $perProduct]];
    }
}
