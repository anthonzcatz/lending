<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\Expense;
use Illuminate\Http\Request;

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
            ->paginate((int) $request->integer('per_page', 20));
    }

    public function show(Expense $expense)
    {
        return ['data' => $expense];
    }

    public function store(Request $request)
    {
        $data = $request->validate([
            'category' => ['required', 'string', 'max:48'],
            'amount' => ['required', 'numeric', 'min:0.01'],
            'date' => ['required', 'date'],
            'description' => ['nullable', 'string', 'max:255'],
            'vendor' => ['nullable', 'string', 'max:120'],
        ]);

        $expense = \Illuminate\Support\Facades\DB::transaction(function () use ($data) {
            $expense = Expense::create([
                ...$data,
                'description' => $data['description'] ?? '',
                'recorded_by' => auth()->id(),
            ]);
            app(\App\Services\AccountingPoster::class)->postExpense($expense, auth()->id());
            ActivityLog::record('expense.created', 'expense', $expense->id, [
                'category' => $expense->category,
                'amount' => $expense->amount,
                'vendor' => $expense->vendor,
            ]);
            return $expense;
        });

        return response()->json(['data' => $expense], 201);
    }
}
