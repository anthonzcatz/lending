<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\Investor;
use App\Models\ProfitDistribution;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class ProfitDistributionController extends Controller
{
    public function index(Request $request)
    {
        $query = ProfitDistribution::query()->with('investor');
        if ($search = $request->string('search')->trim()->toString()) {
            $query->whereHas('investor', fn ($i) => $i->where('name', 'like', "%{$search}%"));
        }
        if ($period = $request->string('period')->trim()->toString()) {
            $query->where('period', $period);
        }
        return $query->latest('period')
            ->paginate((int) $request->integer('per_page', 20));
    }

    /**
     * Proposed allocation for a period — each active investor's
     * share of a given total profit (defaults to a computed net).
     */
    public function preview(Request $request)
    {
        $period = $request->string('period', now()->format('Y-m'))->toString();
        $totalProfit = (float) $request->input('total_profit', 0);

        $allocations = Investor::where('status', 'active')
            ->orderBy('name')
            ->get()
            ->map(fn ($inv) => [
                'investor_id' => $inv->id,
                'investor_name' => $inv->name,
                'share_percent' => (float) $inv->share_percent,
                'amount' => round($totalProfit * $inv->share_percent / 100, 2),
            ]);

        return ['data' => [
            'period' => $period,
            'total_profit' => $totalProfit,
            'allocations' => $allocations,
        ]];
    }

    public function store(Request $request)
    {
        $data = $request->validate([
            'period' => ['required', 'regex:/^\d{4}-\d{2}$/'],
            'total_profit' => ['required', 'numeric', 'min:0'],
        ]);

        $created = DB::transaction(function () use ($data) {
            $rows = [];
            foreach (Investor::where('status', 'active')->get() as $inv) {
                $amount = round($data['total_profit'] * $inv->share_percent / 100, 2);
                if ($amount <= 0) continue;
                $distribution = ProfitDistribution::create([
                    'investor_id' => $inv->id,
                    'period' => $data['period'],
                    'amount' => $amount,
                    'share_percent' => $inv->share_percent,
                    'status' => 'distributed',
                    'distributed_at' => now(),
                ]);
                app(\App\Services\AccountingPoster::class)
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

        return response()->json(['data' => $created], 201);
    }
}
