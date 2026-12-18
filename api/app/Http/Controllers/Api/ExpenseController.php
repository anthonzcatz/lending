<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\Expense;
use App\Services\AccountingPoster;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class ExpenseController extends Controller
{
    public function index(Request $request)
    {
        $query = Expense::query();
        if ($search = $request->string('search')->trim()->toString()) {
            $query->where(function ($q) use ($search) {
                $q->where('description', 'like', "%{$search}%")
                    ->orWhere('vendor', 'like', "%{$search}%")
                    ->orWhere('category', 'like', "%{$search}%");
            });
        }
        if ($category = $request->string('category')->trim()->toString()) {
            $query->where('category', $category);
        }

        return $query->latest('date')
            ->paginate($this->perPage($request, 20));
    }

    public function show(Expense $expense)
    {
        return ['data' => $expense];
    }

    public function store(Request $request)
    {
        $this->authorizeExpensesManage($request);

        $data = $request->validate([
            'category' => ['required', 'string', 'max:48'],
            'amount' => ['required', 'numeric', 'decimal:0,2', 'min:0.01'],
            'date' => ['required', 'date'],
            'description' => ['nullable', 'string', 'max:255'],
            'vendor' => ['nullable', 'string', 'max:120'],
        ]);

        $expense = DB::transaction(function () use ($data) {
            $expense = Expense::create([
                ...$data,
                'description' => $data['description'] ?? '',
                'recorded_by' => auth()->id(),
                'branch_id' => auth()->user()->branchRestriction(),
            ]);
            app(AccountingPoster::class)->postExpense($expense, auth()->id());
            ActivityLog::record('expense.created', 'expense', $expense->id, [
                'category' => $expense->category,
                'amount' => $expense->amount,
                'vendor' => $expense->vendor,
            ]);

            return $expense;
        });

        return response()->json(['data' => $expense], 201);
    }

    /**
     * Void an expense — the amount returns to cash through an inverting
     * journal entry, so the audit trail keeps both the mistake and its
     * correction. Voided expenses drop out of every total because
     * reporting queries filter on status = posted.
     */
    public function void(Request $request, Expense $expense)
    {
        $this->authorizeExpensesManage($request);

        $data = $request->validate([
            'reason' => ['required', 'string', 'min:3', 'max:255'],
        ]);

        abort_if($expense->status === 'voided', 422, 'Expense is already voided.');

        DB::transaction(function () use ($expense, $data) {
            $expense = Expense::query()
                ->whereKey($expense->id)
                ->lockForUpdate()
                ->firstOrFail();
            abort_if($expense->status === 'voided', 422, 'Expense is already voided.');

            $expense->update(['status' => 'voided']);
            app(AccountingPoster::class)
                ->postExpenseReversal($expense, $data['reason'], auth()->id());
            ActivityLog::record('expense.voided', 'expense', $expense->id, [
                'amount' => $expense->amount,
                'reason' => $data['reason'],
            ]);
        });

        return ['data' => $expense->fresh()];
    }

    private function authorizeExpensesManage(Request $request): void
    {
        $permissions = $request->user()->resolvedPermissions();
        abort_unless(
            in_array('*', $permissions) || in_array('expenses.manage', $permissions),
            403,
        );
    }
}
