<?php

namespace App\Services;

use App\Models\Account;
use App\Models\BankAccount;
use App\Models\CapitalTransaction;
use App\Models\Expense;
use App\Models\Investor;
use App\Models\JournalEntry;
use App\Models\Loan;
use App\Models\Payment;
use App\Models\ProfitDistribution;
use Illuminate\Support\Facades\DB;

/**
 * Automated double-entry posting for loan operations (cash basis).
 *
 * Every hook runs inside the caller's DB transaction, so a journal
 * entry can never exist for an operation that rolled back. Entries
 * carry source_type/source_id so reversals can find and invert them.
 *
 * Cash-basis model: interest and penalty income are recognized when
 * collected, not accrued. Loans receivable therefore tracks principal
 * only, and write-offs expense the outstanding principal — uncollected
 * interest/penalty simply never enters the books.
 */
class AccountingPoster
{
    /**
     * Standard chart-of-accounts codes auto-provisioned per org, so
     * databases seeded before this feature still work.
     */
    private const STANDARD_ACCOUNTS = [
        '1000' => ['Cash on hand', 'asset'],
        '1005' => ['Bank clearing', 'asset'],
        '1010' => ['Cash in bank', 'asset'],
        '1100' => ['Loans receivable', 'asset'],
        '2000' => ['Investor capital', 'equity'],
        '2100' => ['Customer overpayments', 'liability'],
        '3000' => ['Retained earnings', 'equity'],
        '4000' => ['Interest income', 'income'],
        '4100' => ['Penalty income', 'income'],
        '4200' => ['Recovery income', 'income'],
        '5000' => ['Operating expenses', 'expense'],
        '5100' => ['Bad debt expense', 'expense'],
    ];

    /** Disbursement: Dr Loans receivable / Cr Cash (principal). */
    public function postDisbursement(Loan $loan, ?int $byUserId = null): void
    {
        $this->post(
            (int) $loan->organization_id,
            "Loan disbursement {$loan->loan_no}",
            [['1100', '1000', (float) $loan->principal]],
            Loan::class,
            $loan->id,
            'disbursement',
            $byUserId,
            $loan->disbursed_at ? (string) $loan->disbursed_at : null,
        );
    }

    /**
     * Payment collection: Dr Cash / Cr receivable+income legs.
     * Written-off loans credit recovery income for the full amount
     * instead — their receivable was already expensed.
     */
    public function postPayment(Payment $payment, Loan $loan, ?int $byUserId = null): void
    {
        $amount = (float) $payment->amount;
        // Bank transfers are clearing receipts until reconciliation proves
        // they reached a bank account. Other supported methods are treated
        // as cash-equivalent collections in this cash-basis ledger.
        $debitCode = $payment->method === 'bank_transfer' ? '1005' : '1000';
        if ($loan->status === 'written_off' || $loan->written_off_at !== null) {
            $legs = [[$debitCode, '4200', $amount]];
        } else {
            $legs = [];
            $legs[] = [$debitCode, '1100', (float) $payment->principal_paid];
            $legs[] = [$debitCode, '4000', (float) $payment->interest_paid];
            $legs[] = [$debitCode, '4100', (float) $payment->penalty_paid];
            $excess = (float) ($payment->excess_amount ?? 0);
            if ($excess > 0) {
                // Overpayment is a liability until applied or refunded.
                $legs[] = [$debitCode, '2100', $excess];
            }
        }
        $this->post(
            (int) $payment->organization_id,
            "Payment {$payment->receipt_no} — loan {$loan->loan_no}",
            $legs,
            Payment::class,
            $payment->id,
            'payment',
            $byUserId,
        );
    }

    /**
     * Move a cleared bank transfer out of clearing and into cash in
     * bank. The entry shares the payment source so reversing the receipt
     * automatically reverses this movement as well.
     */
    public function postBankReconciliation(
        Payment $payment,
        BankAccount $bankAccount,
        ?int $byUserId = null,
    ): void {
        $this->post(
            (int) $payment->organization_id,
            "Bank reconciliation {$payment->receipt_no} — {$bankAccount->bank_name}",
            [['1010', '1005', (float) $payment->amount]],
            Payment::class,
            $payment->id,
            'bank-clearing',
            $byUserId,
        );
    }

    /** Reversal: invert every entry originally posted for the payment. */
    public function postPaymentReversal(Payment $payment, string $reason, ?int $byUserId = null): void
    {
        $originals = JournalEntry::withoutGlobalScopes()
            ->where('organization_id', $payment->organization_id)
            ->where('source_type', Payment::class)
            ->where('source_id', $payment->id)
            ->where('status', 'posted')
            ->get();

        foreach ($originals as $entry) {
            $reversal = JournalEntry::create([
                'organization_id' => $entry->organization_id,
                'entry_no' => app(DocumentNumberGenerator::class)->journalEntryNumber((int) $entry->organization_id),
                'date' => now()->toDateString(),
                'description' => "Reversal of {$entry->description}. Reason: {$reason}",
                'debit_account_id' => $entry->credit_account_id,
                'credit_account_id' => $entry->debit_account_id,
                'amount' => $entry->amount,
                'status' => 'posted',
                'recorded_by' => $byUserId,
                'source_type' => Payment::class,
                'source_id' => $payment->id,
            ]);
            $this->applyToBalances($reversal);
            $entry->update(['status' => 'reversed']);
        }
    }

    /** Reversal: invert every entry originally posted for the expense. */
    public function postExpenseReversal(Expense $expense, string $reason, ?int $byUserId = null): void
    {
        $originals = JournalEntry::withoutGlobalScopes()
            ->where('organization_id', $expense->organization_id)
            ->where('source_type', Expense::class)
            ->where('source_id', $expense->id)
            ->where('status', 'posted')
            ->get();

        foreach ($originals as $entry) {
            $reversal = JournalEntry::create([
                'organization_id' => $entry->organization_id,
                'entry_no' => app(DocumentNumberGenerator::class)->journalEntryNumber((int) $entry->organization_id),
                'date' => now()->toDateString(),
                'description' => "Reversal of {$entry->description}. Reason: {$reason}",
                'debit_account_id' => $entry->credit_account_id,
                'credit_account_id' => $entry->debit_account_id,
                'amount' => $entry->amount,
                'status' => 'posted',
                'recorded_by' => $byUserId,
                'source_type' => Expense::class,
                'source_id' => $expense->id,
            ]);
            $this->applyToBalances($reversal);
            $entry->update(['status' => 'reversed']);
        }
    }

    /** Write-off: Dr Bad debt expense / Cr Loans receivable (principal). */
    public function postWriteOff(Loan $loan, ?int $byUserId = null): void
    {
        $this->post(
            (int) $loan->organization_id,
            "Write-off loan {$loan->loan_no}",
            [['5100', '1100', (float) $loan->outstanding_principal]],
            Loan::class,
            $loan->id,
            'writeoff',
            $byUserId,
        );
    }

    /**
     * Investor capital flow. Contribution: Dr Cash / Cr Investor
     * capital. Withdrawal inverts it.
     */
    public function postCapitalTransaction(
        CapitalTransaction $tx,
        Investor $investor,
        ?int $byUserId = null,
    ): void {
        $legs = $tx->type === 'withdrawal'
            ? [['2000', '1000', (float) $tx->amount]]
            : [['1000', '2000', (float) $tx->amount]];
        $this->post(
            (int) $tx->organization_id,
            "Investor capital {$tx->type} — {$investor->name}",
            $legs,
            CapitalTransaction::class,
            $tx->id,
            'capital',
            $byUserId,
        );
    }

    /** Profit distribution payout: Dr Retained earnings / Cr Cash. */
    public function postProfitDistribution(
        ProfitDistribution $distribution,
        Investor $investor,
        ?int $byUserId = null,
    ): void {
        $this->post(
            (int) $distribution->organization_id,
            "Profit distribution {$distribution->period} — {$investor->name}",
            [['3000', '1000', (float) $distribution->amount]],
            ProfitDistribution::class,
            $distribution->id,
            'distribution',
            $byUserId,
        );
    }

    /** Operating expense: Dr Operating expenses / Cr Cash. */
    public function postExpense(Expense $expense, ?int $byUserId = null): void
    {
        $this->post(
            (int) $expense->organization_id,
            "Expense — {$expense->description}",
            [['5000', '1000', (float) $expense->amount]],
            Expense::class,
            $expense->id,
            'expense',
            $byUserId,
            (string) $expense->date,
        );
    }

    /**
     * Historical settlement for pre-system or seeded loans whose
     * payments predate automation: credits receivable + interest
     * income so the ledger stays coherent. Not used in production
     * flows — real payments post their own entries.
     */
    public function postLegacySettlement(Loan $loan, ?int $byUserId = null): void
    {
        $legs = [
            ['1000', '1100', (float) $loan->principal],
            ['1000', '4000', (float) $loan->interest_amount],
        ];
        $this->post(
            (int) $loan->organization_id,
            "Legacy settlement {$loan->loan_no}",
            $legs,
            Loan::class,
            $loan->id,
            'legacy-settlement',
            $byUserId,
            $loan->disbursed_at ? (string) $loan->disbursed_at : null,
        );
    }

    /**
     * Create one journal entry per non-zero leg and update account
     * balances. Skips zero-amount legs so books stay clean.
     */
    private function post(
        int $orgId,
        string $description,
        array $legs,
        string $sourceType,
        int $sourceId,
        string $tag,
        ?int $byUserId,
        ?string $date = null,
    ): void {
        foreach ($legs as [$debitCode, $creditCode, $amount]) {
            $amount = round((float) $amount, 2);
            if ($amount <= 0.004) {
                continue;
            }
            $entry = JournalEntry::create([
                'organization_id' => $orgId,
                'entry_no' => app(DocumentNumberGenerator::class)->journalEntryNumber($orgId),
                'date' => $date ?? now()->toDateString(),
                'description' => "{$description} [{$tag}]",
                'debit_account_id' => $this->account($orgId, $debitCode)->id,
                'credit_account_id' => $this->account($orgId, $creditCode)->id,
                'amount' => $amount,
                'status' => 'posted',
                'recorded_by' => $byUserId,
                'source_type' => $sourceType,
                'source_id' => $sourceId,
            ]);
            $this->applyToBalances($entry);
        }
    }

    /**
     * Debit increases asset/expense accounts and decreases the rest;
     * credit does the opposite.
     */
    public function applyToBalances(JournalEntry $entry): void
    {
        $debit = Account::withoutGlobalScopes()->find($entry->debit_account_id);
        $credit = Account::withoutGlobalScopes()->find($entry->credit_account_id);
        if ($debit) {
            $increases = in_array($debit->type, ['asset', 'expense'], true);
            Account::withoutGlobalScopes()
                ->whereKey($debit->id)
                ->{$increases ? 'increment' : 'decrement'}('balance', $entry->amount);
        }
        if ($credit) {
            $increases = ! in_array($credit->type, ['asset', 'expense'], true);
            Account::withoutGlobalScopes()
                ->whereKey($credit->id)
                ->{$increases ? 'increment' : 'decrement'}('balance', $entry->amount);
        }
    }

    private function account(int $orgId, string $code): Account
    {
        $account = Account::withoutGlobalScopes()
            ->where('organization_id', $orgId)
            ->where('code', $code)
            ->first();
        if ($account) {
            return $account;
        }
        [$name, $type] = self::STANDARD_ACCOUNTS[$code];

        DB::table('accounts')->insertOrIgnore([
            'organization_id' => $orgId,
            'code' => $code,
            'name' => $name,
            'type' => $type,
            'balance' => 0,
            'is_active' => true,
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $account = Account::withoutGlobalScopes()
            ->where('organization_id', $orgId)
            ->where('code', $code)
            ->first();
        if ($account === null) {
            throw new \RuntimeException("Unable to provision chart account {$code}.");
        }

        return $account;
    }
}
