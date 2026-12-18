<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Account;
use App\Models\ActivityLog;
use App\Models\BankAccount;
use App\Models\JournalEntry;
use App\Models\Payment;
use App\Services\AccountingPoster;
use App\Services\DocumentNumberGenerator;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class AccountingController extends Controller
{
    public function accounts(Request $request)
    {
        $this->requireUnrestrictedBranch($request, 'Accounting records');

        return ['data' => Account::where('is_active', true)->orderBy('code')->get()];
    }

    public function journalEntries(Request $request)
    {
        $this->requireUnrestrictedBranch($request, 'Accounting records');
        $query = JournalEntry::query()->with(['debitAccount', 'creditAccount']);
        if ($search = $request->string('search')->trim()->toString()) {
            $query->where(function ($q) use ($search) {
                $q->where('entry_no', 'like', "%{$search}%")
                    ->orWhere('description', 'like', "%{$search}%");
            });
        }

        return $query->latest('date')
            ->paginate($this->perPage($request, 20));
    }

    public function storeJournalEntry(Request $request)
    {
        $this->requireUnrestrictedBranch($request, 'Accounting records');
        $this->authorizeAccountingManage($request);

        $data = $request->validate([
            'date' => ['required', 'date'],
            'description' => ['required', 'string', 'max:255'],
            'debit_account_id' => [
                'required',
                Rule::exists('accounts', 'id')->where(
                    fn ($query) => $query->where('organization_id', $request->user()->organization_id)
                        ->where('is_active', true),
                ),
                'different:credit_account_id',
            ],
            'credit_account_id' => [
                'required',
                Rule::exists('accounts', 'id')->where(
                    fn ($query) => $query->where('organization_id', $request->user()->organization_id)
                        ->where('is_active', true),
                ),
            ],
            'amount' => ['required', 'numeric', 'decimal:0,2', 'min:0.01'],
        ]);

        $entry = DB::transaction(function () use ($data) {
            $entry = JournalEntry::create([
                ...$data,
                'entry_no' => app(DocumentNumberGenerator::class)
                    ->journalEntryNumber((int) auth()->user()->organization_id),
                'recorded_by' => auth()->id(),
            ]);
            app(AccountingPoster::class)->applyToBalances($entry);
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
        $this->requireUnrestrictedBranch($request, 'Accounting records');
        $rows = JournalEntry::where(function ($q) use ($account) {
            $q->where('debit_account_id', $account->id)
                ->orWhere('credit_account_id', $account->id);
        })
            ->orderBy('date')->orderBy('id')
            ->paginate($this->perPage($request, 25));

        $running = 0.0;
        $rows->setCollection($rows->getCollection()->map(function ($e) use ($account, &$running) {
            $debit = $e->debit_account_id === $account->id ? (float) $e->amount : 0;
            $credit = $e->credit_account_id === $account->id ? (float) $e->amount : 0;
            $running += in_array($account->type, ['asset', 'expense'], true)
                ? $debit - $credit
                : $credit - $debit;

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

    public function bankAccounts(Request $request)
    {
        $this->requireUnrestrictedBranch($request, 'Accounting records');

        return ['data' => BankAccount::orderBy('bank_name')->get()];
    }

    public function storeBankAccount(Request $request)
    {
        $this->requireUnrestrictedBranch($request, 'Accounting records');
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
        $this->requireUnrestrictedBranch($request, 'Accounting records');
        $this->authorizeAccountingManage($request);

        $data = $request->validate([
            'bank_name' => ['sometimes', 'string', 'max:120'],
            'account_name' => ['sometimes', 'string', 'max:120'],
            'account_no' => ['sometimes', 'string', 'max:60'],
        ]);

        $before = $bankAccount->getAttributes();
        $bankAccount->update($data);

        ActivityLog::record('bank_account.updated', 'bank_account', $bankAccount->id, [
            'changes' => ActivityLog::diff($bankAccount, $before) ?: null,
        ]);

        return ['data' => $bankAccount->fresh()];
    }

    /**
     * Natural-balance total for standard chart-of-accounts codes.
     *
     * @param  list<string>  $codes
     */
    private function accountBalance(int $organizationId, array $codes): float
    {
        return (float) Account::withoutGlobalScopes()
            ->where('organization_id', $organizationId)
            ->whereIn('code', $codes)
            ->sum('balance');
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
    public function cashPosition(Request $request)
    {
        $this->requireUnrestrictedBranch($request, 'Accounting records');
        $organizationId = $request->user()->organization_id;
        $branchRestriction = $request->user()->branchRestriction();
        $bankTotal = (float) BankAccount::sum('balance');
        $cashOnHand = $this->accountBalance((int) $organizationId, ['1000']);
        $bankClearing = $this->accountBalance((int) $organizationId, ['1005']);
        $cashInBank = $this->accountBalance((int) $organizationId, ['1010']);
        $receivable = (float) DB::table('loans')
            ->where('organization_id', $organizationId)
            ->when(
                $branchRestriction !== null,
                fn ($query) => $query->where('branch_id', $branchRestriction),
            )
            ->where('status', 'active')
            ->selectRaw('COALESCE(SUM(outstanding_principal + outstanding_interest),0) as t')
            ->value('t');
        $payables = (float) DB::table('expenses')
            ->where('organization_id', $organizationId)
            ->when(
                $branchRestriction !== null,
                fn ($query) => $query->where('branch_id', $branchRestriction),
            )
            ->where('status', 'pending')
            ->sum('amount');

        return ['data' => [
            'cash_on_hand' => $cashOnHand,
            'bank_clearing' => $bankClearing,
            'bank_total' => $bankTotal,
            'bank_ledger_balance' => $cashInBank,
            'available_cash' => round($cashOnHand + $bankClearing + $cashInBank, 2),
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
        $this->requireUnrestrictedBranch($request, 'Accounting records');
        $rows = DB::table('payments')
            ->where('payments.organization_id', $request->user()->organization_id)
            ->where('payments.method', 'bank_transfer')
            ->where('payments.status', 'posted')
            ->where(function ($query) use ($bankAccount) {
                $query->where('payments.bank_account_id', $bankAccount->id)
                    ->orWhere(function ($unassigned) {
                        $unassigned->whereNull('payments.bank_account_id')
                            ->whereNull('payments.reconciled_at');
                    });
            })
            ->leftJoin('borrowers', 'borrowers.id', '=', 'payments.borrower_id')
            ->select([
                'payments.id',
                'payments.paid_at as date',
                'payments.receipt_no as reference',
                DB::raw("CONCAT(borrowers.first_name, ' ', borrowers.last_name) as description"),
                'payments.amount',
                'payments.bank_account_id',
                'payments.reconciled_at',
            ])
            ->orderByRaw('payments.reconciled_at IS NOT NULL, payments.paid_at DESC')
            ->paginate($this->perPage($request, 25));

        $rows->through(fn ($payment) => [
            'id' => (int) $payment->id,
            'date' => $payment->date,
            'reference' => $payment->reference,
            'description' => $payment->description,
            'amount' => (float) $payment->amount,
            'bank_account_id' => $payment->bank_account_id === null
                ? null
                : (int) $payment->bank_account_id,
            'cleared' => $payment->reconciled_at !== null,
            'reconciled_at' => $payment->reconciled_at,
        ]);

        return $rows;
    }

    /**
     * Mark one posted bank-transfer payment as cleared into the selected
     * account. Only cleared receipts affect the bank balance; reversal
     * later subtracts the same amount transactionally.
     */
    public function reconcilePayment(
        Request $request,
        BankAccount $bankAccount,
        Payment $payment,
    ) {
        $this->requireUnrestrictedBranch($request, 'Bank reconciliation');
        $this->authorizeAccountingManage($request);
        abort_unless(
            (int) $payment->organization_id === (int) $request->user()->organization_id,
            404,
        );
        abort_unless(
            $payment->method === 'bank_transfer' && $payment->status === 'posted',
            422,
            'Only posted bank-transfer payments can be reconciled.',
        );
        abort_if(
            $payment->reconciled_at !== null
                && (int) $payment->bank_account_id !== (int) $bankAccount->id,
            422,
            'This payment is already reconciled to a different bank account.',
        );

        $payment = DB::transaction(function () use ($request, $bankAccount, $payment) {
            $payment = Payment::query()
                ->whereKey($payment->id)
                ->lockForUpdate()
                ->firstOrFail();
            abort_unless(
                $payment->method === 'bank_transfer' && $payment->status === 'posted',
                422,
                'Only posted bank-transfer payments can be reconciled.',
            );
            abort_if(
                $payment->reconciled_at !== null
                    && (int) $payment->bank_account_id !== (int) $bankAccount->id,
                422,
                'This payment is already reconciled to a different bank account.',
            );

            if ($payment->reconciled_at === null) {
                $payment->update([
                    'bank_account_id' => $bankAccount->id,
                    'reconciled_at' => now(),
                    'reconciled_by' => $request->user()->id,
                ]);
                BankAccount::query()
                    ->whereKey($bankAccount->id)
                    ->lockForUpdate()
                    ->firstOrFail()
                    ->increment('balance', $payment->amount);
                app(AccountingPoster::class)->postBankReconciliation(
                    $payment,
                    $bankAccount,
                    (int) $request->user()->id,
                );

                ActivityLog::record('bank_payment.reconciled', 'payment', $payment->id, [
                    'bank_account_id' => $bankAccount->id,
                    'amount' => $payment->amount,
                    'receipt_no' => $payment->receipt_no,
                ]);
            }

            return $payment->fresh(['bankAccount', 'reconciler']);
        });

        return ['data' => $payment];
    }
}
