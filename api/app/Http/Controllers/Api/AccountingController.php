<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Account;
use App\Models\ActivityLog;
use App\Models\BankAccount;
use App\Models\JournalEntry;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class AccountingController extends Controller
{
    public function accounts()
    {
        return ['data' => Account::where('is_active', true)->orderBy('code')->get()];
    }

    public function journalEntries(Request $request)
    {
        $query = JournalEntry::query()->with(['debitAccount', 'creditAccount']);
        if ($search = $request->string('search')->trim()->toString()) {
            $query->where(function ($q) use ($search) {
                $q->where('entry_no', 'like', "%{$search}%")
                    ->orWhere('description', 'like', "%{$search}%");
            });
        }

        return $query->latest('date')
            ->paginate((int) $request->integer('per_page', 20));
    }

    public function storeJournalEntry(Request $request)
    {
        $this->authorizeAccountingManage($request);

        $data = $request->validate([
            'date' => ['required', 'date'],
            'description' => ['required', 'string', 'max:255'],
            'debit_account_id' => ['required', 'exists:accounts,id', 'different:credit_account_id'],
            'credit_account_id' => ['required', 'exists:accounts,id'],
            'amount' => ['required', 'numeric', 'min:0.01'],
        ]);

        $entry = DB::transaction(function () use ($data) {
            $entry = JournalEntry::create([
                ...$data,
                'entry_no' => $this->nextEntryNo(),
                'recorded_by' => auth()->id(),
            ]);
            Account::find($data['debit_account_id'])->increment('balance', $data['amount']);
            Account::find($data['credit_account_id'])->decrement('balance', $data['amount']);
            ActivityLog::record('journal.manual_entry', 'journal_entry', $entry->id, [
                'entry_no' => $entry->entry_no,
                'description' => $data['description'],
                'debit_account_id' => $data['debit_account_id'],
                'credit_account_id' => $data['credit_account_id'],
                'amount' => $data['amount'],
            ]);

            return $entry;
        });

        return response()->json(['data' => $entry->load('debitAccount', 'creditAccount')], 201);
    }

    /**
     * General ledger lines for one account with running balance.
     */
    public function ledger(Request $request, Account $account)
    {
        $rows = JournalEntry::where(function ($q) use ($account) {
            $q->where('debit_account_id', $account->id)
                ->orWhere('credit_account_id', $account->id);
        })
            ->orderBy('date')->orderBy('id')
            ->paginate((int) $request->integer('per_page', 25));

        $running = 0.0;
        $rows->setCollection($rows->getCollection()->map(function ($e) use ($account, &$running) {
            $debit = $e->debit_account_id === $account->id ? (float) $e->amount : 0;
            $credit = $e->credit_account_id === $account->id ? (float) $e->amount : 0;
            $running += $debit - $credit;

            return [
                'id' => $e->id,
                'date' => $e->date->toDateString(),
                'description' => $e->description,
                'entry_no' => $e->entry_no,
                'debit' => $debit,
                'credit' => $credit,
                'running_balance' => round($running, 2),
            ];
        }));

        return $rows;
    }

    public function bankAccounts()
    {
        return ['data' => BankAccount::orderBy('bank_name')->get()];
    }

    public function storeBankAccount(Request $request)
    {
        $this->authorizeAccountingManage($request);

        $data = $request->validate([
            'bank_name' => ['required', 'string', 'max:120'],
            'account_name' => ['required', 'string', 'max:120'],
            'account_no' => ['required', 'string', 'max:60'],
        ]);

        $account = BankAccount::create([...$data, 'balance' => 0]);

        ActivityLog::record('bank_account.created', 'bank_account', $account->id, [
            'bank_name' => $account->bank_name,
            'account_name' => $account->account_name,
        ]);

        return response()->json(['data' => $account], 201);
    }

    public function updateBankAccount(Request $request, BankAccount $bankAccount)
    {
        $this->authorizeAccountingManage($request);

        $data = $request->validate([
            'bank_name' => ['sometimes', 'string', 'max:120'],
            'account_name' => ['sometimes', 'string', 'max:120'],
            'account_no' => ['sometimes', 'string', 'max:60'],
        ]);

        $bankAccount->update($data);

        ActivityLog::record('bank_account.updated', 'bank_account', $bankAccount->id, [
            'changes' => ActivityLog::diff($bankAccount) ?: null,
        ]);

        return ['data' => $bankAccount->fresh()];
    }

    private function authorizeAccountingManage(Request $request): void
    {
        $permissions = $request->user()->resolvedPermissions();
        abort_unless(
            in_array('*', $permissions) || in_array('accounting.manage', $permissions),
            403,
        );
    }

    /**
     * Cash position: cash on hand + bank totals + receivable/payables.
     */
    public function cashPosition()
    {
        $bankTotal = (float) BankAccount::sum('balance');
        $cashAccount = (float) Account::where('type', 'asset')
            ->where('name', 'like', '%cash%')
            ->sum('balance');
        $receivable = (float) DB::table('loans')
            ->where('status', 'active')
            ->selectRaw('COALESCE(SUM(outstanding_principal + outstanding_interest),0) as t')
            ->value('t');
        $payables = (float) DB::table('expenses')
            ->where('status', 'pending')
            ->sum('amount');

        return ['data' => [
            'cash_on_hand' => $cashAccount,
            'bank_total' => $bankTotal,
            'receivable' => $receivable,
            'payables' => $payables,
            'banks' => BankAccount::orderBy('bank_name')->get(),
            'movements' => [],
        ]];
    }

    /**
     * Unreconciled statement lines for a bank account — payments
     * received via bank_transfer not yet marked cleared.
     */
    public function reconciliation(Request $request, BankAccount $bankAccount)
    {
        $rows = DB::table('payments')
            ->where('payments.organization_id', $request->user()->organization_id)
            ->where('payments.method', 'bank_transfer')
            ->where('payments.status', 'posted')
            ->leftJoin('borrowers', 'borrowers.id', '=', 'payments.borrower_id')
            ->select([
                'payments.id',
                'payments.paid_at as date',
                'payments.receipt_no as reference',
                DB::raw("CONCAT(borrowers.first_name, ' ', borrowers.last_name) as description"),
                'payments.amount',
                DB::raw("'pending' as cleared"),
            ])
            ->orderByDesc('payments.paid_at')
            ->paginate((int) $request->integer('per_page', 25));

        return $rows;
    }

    private function nextEntryNo(): string
    {
        $count = JournalEntry::withoutGlobalScopes()
            ->where('organization_id', auth()->user()->organization_id)
            ->count() + 1;

        return sprintf('JE-%06d', $count);
    }
}
