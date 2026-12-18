<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\Investor;
use App\Models\ProfitDistribution;
use App\Services\AccountingPoster;
use Illuminate\Database\QueryException;
use Illuminate\Http\Request;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class ProfitDistributionController extends Controller
{
    public function index(Request $request)
    {
        $this->requireUnrestrictedBranch($request, 'Profit distributions');
        $query = ProfitDistribution::query()->with('investor');
        if ($search = $request->string('search')->trim()->toString()) {
            $query->whereHas('investor', fn ($i) => $i->where('name', 'like', "%{$search}%"));
        }
        if ($period = $request->string('period')->trim()->toString()) {
            $query->where('period', $period);
        }

        return $query->latest('period')
            ->paginate($this->perPage($request, 20));
    }

    /**
     * Proposed allocation for a period — each active investor's
     * share of a given total profit (defaults to a computed net).
     */
    public function preview(Request $request)
    {
        $this->requireUnrestrictedBranch($request, 'Profit distributions');
        $period = $request->string('period', now()->format('Y-m'))->toString();
        $totalProfit = (float) $request->input('total_profit', 0);

        $investors = Investor::where('status', 'active')
            ->orderBy('name')
            ->get();
        $amounts = $this->allocateProfitExactly($investors, $totalProfit);
        $allocations = $investors->map(fn ($inv) => [
            'investor_id' => $inv->id,
            'investor_name' => $inv->name,
            'share_percent' => (float) $inv->share_percent,
            'amount' => $amounts[$inv->id] ?? 0.0,
        ]);

        return ['data' => [
            'period' => $period,
            'total_profit' => $totalProfit,
            'allocations' => $allocations,
        ]];
    }

    public function store(Request $request)
    {
        $this->requireUnrestrictedBranch($request, 'Profit distributions');
        $data = $request->validate([
            'period' => ['required', 'regex:/^\d{4}-\d{2}$/'],
            'total_profit' => ['required', 'numeric', 'decimal:0,2', 'min:0.01'],
        ]);

        $month = (int) substr($data['period'], 5, 2);
        if ($month < 1 || $month > 12) {
            throw ValidationException::withMessages([
                'period' => ['Enter a valid distribution period in YYYY-MM format.'],
            ]);
        }

        if (ProfitDistribution::where('period', $data['period'])->exists()) {
            throw ValidationException::withMessages([
                'period' => ['Profit has already been distributed for this period.'],
            ]);
        }

        try {
            $created = DB::transaction(function () use ($data) {
                $rows = [];
                $investors = Investor::where('status', 'active')->orderBy('id')->lockForUpdate()->get();
                $amounts = $this->allocateProfitExactly($investors, (float) $data['total_profit']);
                if ($amounts === []) {
                    throw ValidationException::withMessages([
                        'total_profit' => ['There are no active investors with a positive profit share.'],
                    ]);
                }
                foreach ($investors as $inv) {
                    $amount = $amounts[$inv->id] ?? 0.0;
                    if ($amount <= 0) {
                        continue;
                    }
                    $distribution = ProfitDistribution::create([
                        'investor_id' => $inv->id,
                        'period' => $data['period'],
                        'amount' => $amount,
                        'share_percent' => $inv->share_percent,
                        'status' => 'distributed',
                        'distributed_at' => now(),
                    ]);
                    app(AccountingPoster::class)
                        ->postProfitDistribution($distribution, $inv, auth()->id());
                    $rows[] = $distribution;
                    $inv->increment('profit_earned', $amount);
                    ActivityLog::record('profit.distributed', 'investor', $inv->id, [
                        'period' => $data['period'],
                        'amount' => $amount,
                        'share_percent' => $inv->share_percent,
                    ]);
                }

                return $rows;
            });
        } catch (QueryException $exception) {
            if (($exception->errorInfo[0] ?? null) !== '23000') {
                throw $exception;
            }
            throw ValidationException::withMessages([
                'period' => ['Profit has already been distributed for this period.'],
            ]);
        }

        return response()->json(['data' => $created], 201);
    }

    /**
     * Allocate a profit total cent-exactly across investor shares using
     * largest-remainder rounding. This keeps the rows' sum exactly equal
     * to the declared distributable profit even when shares contain
     * repeating decimals.
     *
     * @param  Collection<int, Investor>  $investors
     * @return array<int, float> amounts keyed by investor id
     */
    private function allocateProfitExactly(Collection $investors, float $totalProfit): array
    {
        $totalCents = (int) round($totalProfit * 100);
        $shares = $investors
            ->mapWithKeys(fn (Investor $investor) => [
                $investor->id => max(0.0, (float) $investor->share_percent),
            ])
            ->filter(fn (float $share): bool => $share > 0);
        $shareTotal = (float) $shares->sum();
        if ($totalCents <= 0 || $shareTotal <= 0) {
            return [];
        }

        $allocations = [];
        $remainders = [];
        $allocatedCents = 0;
        foreach ($shares as $investorId => $share) {
            $exactCents = $totalCents * $share / $shareTotal;
            $cents = (int) floor($exactCents);
            $allocations[$investorId] = $cents;
            $remainders[$investorId] = $exactCents - $cents;
            $allocatedCents += $cents;
        }

        $remainingCents = $totalCents - $allocatedCents;
        $byRemainder = collect($remainders)
            ->sortByDesc(fn (float $remainder): float => $remainder)
            ->keys()
            ->values();
        foreach ($byRemainder as $investorId) {
            if ($remainingCents <= 0) {
                break;
            }
            $allocations[$investorId]++;
            $remainingCents--;
        }

        foreach ($allocations as $investorId => $cents) {
            $allocations[$investorId] = round($cents / 100, 2);
        }

        return $allocations;
    }
}
