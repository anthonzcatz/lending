<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\CapitalTransaction;
use App\Models\Investor;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class InvestorController extends Controller
{
    public function index(Request $request)
    {
        $query = Investor::query();
        if ($search = $request->string('search')->trim()->toString()) {
            $query->where(function ($q) use ($search) {
                $q->where('name', 'like', "%{$search}%")
                    ->orWhere('email', 'like', "%{$search}%");
            });
        }
        if ($status = $request->string('status')->trim()->toString()) {
            $query->where('status', $status);
        }
        return $query->orderBy('name')
            ->paginate((int) $request->integer('per_page', 20));
    }

    public function show(Investor $investor)
    {
        return ['data' => $investor];
    }

    public function store(Request $request)
    {
        $this->authorizeManage($request);

        $data = $request->validate([
            'name' => ['required', 'string', 'max:120'],
            'email' => ['nullable', 'email', 'max:160'],
            'phone' => ['nullable', 'string', 'max:32'],
        ]);

        $investor = Investor::create([
            'name' => $data['name'],
            'email' => $data['email'] ?? null,
            'phone' => $data['phone'] ?? null,
            'status' => 'active',
            'total_capital' => 0,
            'share_percent' => 0,
            'profit_earned' => 0,
        ]);

        ActivityLog::record('investor.created', 'investor', $investor->id, [
            'name' => $investor->name,
        ]);

        return response()->json(['data' => $investor], 201);
    }

    public function update(Request $request, Investor $investor)
    {
        $this->authorizeManage($request);

        $data = $request->validate([
            'name' => ['sometimes', 'string', 'max:120'],
            'email' => ['nullable', 'email', 'max:160'],
            'phone' => ['nullable', 'string', 'max:32'],
            'status' => ['sometimes', 'in:active,inactive'],
        ]);

        $investor->update($data);

        ActivityLog::record('investor.updated', 'investor', $investor->id, [
            'changes' => ActivityLog::diff($investor) ?: null,
        ]);

        return ['data' => $investor->fresh()];
    }

    private function authorizeManage(Request $request): void
    {
        $permissions = $request->user()->resolvedPermissions();
        abort_unless(
            in_array('*', $permissions) || in_array('investors.manage', $permissions),
            403,
        );
    }

    public function capital(Request $request, Investor $investor)
    {
        return $investor->capitalTransactions()
            ->latest('transacted_at')
            ->paginate((int) $request->integer('per_page', 20));
    }

    public function transact(Request $request, Investor $investor)
    {
        $data = $request->validate([
            'type' => ['required', 'in:contribution,withdrawal'],
            'amount' => ['required', 'numeric', 'min:1'],
            'notes' => ['nullable', 'string', 'max:500'],
        ]);

        $tx = DB::transaction(function () use ($investor, $data) {
            $delta = $data['type'] === 'contribution' ? $data['amount'] : -$data['amount'];
            $newCapital = max(0, $investor->total_capital + $delta);
            $investor->update(['total_capital' => $newCapital]);
            $this->refreshShares($investor->organization_id);

            $tx = CapitalTransaction::create([
                'investor_id' => $investor->id,
                'type' => $data['type'],
                'amount' => $data['amount'],
                'status' => 'posted',
                'transacted_at' => now(),
                'recorded_by' => auth()->id(),
                'notes' => $data['notes'] ?? null,
            ]);
            app(\App\Services\AccountingPoster::class)
                ->postCapitalTransaction($tx, $investor, auth()->id());
            ActivityLog::record('capital.' . $data['type'], 'investor', $investor->id, [
                'amount' => $data['amount'],
                'new_total_capital' => $newCapital,
                'notes' => $data['notes'] ?? null,
            ]);
            return $tx;
        });

        return response()->json(['data' => $tx->load('investor')], 201);
    }

    /**
     * Simple investor statement: totals + ledger lines for a period.
     */
    public function statement(Request $request, Investor $investor)
    {
        $from = $request->date('from') ?? now()->startOfYear();
        $to = $request->date('to') ?? now();

        $capital = $investor->capitalTransactions()
            ->whereBetween('transacted_at', [$from, $to->copy()->endOfDay()])
            ->orderBy('transacted_at')
            ->get();
        $distributions = $investor->distributions()
            ->whereBetween('created_at', [$from, $to->copy()->endOfDay()])
            ->orderBy('created_at')
            ->get();

        $lines = collect();
        foreach ($capital as $tx) {
            $lines->push([
                'date' => $tx->transacted_at->toDateString(),
                'description' => ucfirst($tx->type),
                'debit' => $tx->type === 'withdrawal' ? (float) $tx->amount : 0,
                'credit' => $tx->type === 'contribution' ? (float) $tx->amount : 0,
            ]);
        }
        foreach ($distributions as $d) {
            $lines->push([
                'date' => ($d->distributed_at ?? $d->created_at)->toDateString(),
                'description' => "Profit share {$d->period}",
                'debit' => 0,
                'credit' => (float) $d->amount,
            ]);
        }

        $running = 0.0;
        $lines = $lines->sortBy('date')->values()->map(function ($l) use (&$running) {
            $running += $l['credit'] - $l['debit'];
            $l['balance'] = round($running, 2);
            return $l;
        });

        return ['data' => [
            'investor' => $investor->name,
            'from' => $from->toDateString(),
            'to' => $to->toDateString(),
            'total_capital' => (float) $investor->total_capital,
            'profit_earned' => (float) $investor->profit_earned,
            'share_percent' => (float) $investor->share_percent,
            'total_contributions' => (float) $capital->where('type', 'contribution')->sum('amount'),
            'total_withdrawals' => (float) $capital->where('type', 'withdrawal')->sum('amount'),
            'total_distributions' => (float) $distributions->sum('amount'),
            'lines' => $lines,
        ]];
    }

    /**
     * Recompute each investor's share percent from capital totals.
     */
    private function refreshShares(int $orgId): void
    {
        $total = Investor::where('organization_id', $orgId)
            ->where('status', 'active')
            ->sum('total_capital');
        if ($total <= 0) return;

        foreach (Investor::where('organization_id', $orgId)->where('status', 'active')->get() as $inv) {
            $inv->update(['share_percent' => round($inv->total_capital / $total * 100, 3)]);
        }
    }
}
