<?php

namespace Database\Seeders;

use App\Models\Account;
use App\Models\BankAccount;
use App\Models\Borrower;
use App\Models\Branch;
use App\Models\CapitalTransaction;
use App\Models\Expense;
use App\Models\Investor;
use App\Models\Loan;
use App\Models\LoanProduct;
use App\Models\LoanSchedule;
use App\Models\Organization;
use App\Models\ProfitDistribution;
use App\Models\PromiseToPay;
use App\Models\User;
use App\Services\AccountingPoster;
use App\Services\PaymentService;
use App\Services\WriteOffService;
use Carbon\Carbon;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;

/**
 * Demo organization with realistic ₱ lending data so every screen
 * renders real figures — borrowers, approved loans with schedules,
 * posted payments, investors, expenses, COA, bank accounts.
 */
class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        DB::statement('SET FOREIGN_KEY_CHECKS=0');
        foreach ([
            'activity_logs', 'bank_accounts', 'borrower_documents',
            'borrowers', 'branches', 'capital_transactions', 'expenses',
            'investors', 'journal_entries', 'accounts', 'loan_products',
            'loan_schedules', 'loans', 'organizations', 'payments', 'penalty_accruals',
            'promise_to_pays', 'profit_distributions', 'settings', 'users', 'notifications',
            'personal_access_tokens', 'document_counters', 'organization_sync_revisions',
        ] as $table) {
            DB::table($table)->truncate();
        }
        DB::statement('SET FOREIGN_KEY_CHECKS=1');

        // ── Organization + branches ──────────────────────────────────
        $org = Organization::create([
            'name' => 'Sample Lending Corp.',
            'currency' => 'PHP',
            'timezone' => 'Asia/Manila',
        ]);
        $main = Branch::create(['organization_id' => $org->id, 'name' => 'Main Office', 'is_main' => true]);
        $north = Branch::create(['organization_id' => $org->id, 'name' => 'North Branch', 'is_main' => false]);

        // ── Users ────────────────────────────────────────────────────
        $admin = User::create([
            'organization_id' => $org->id,
            'branch_id' => $main->id,
            'name' => 'Admin User',
            'email' => 'admin@lending.test',
            'password' => Hash::make('password123'),
            'must_change_password' => true,
            'role' => 'admin',
        ]);
        $manager = User::create([
            'organization_id' => $org->id,
            'branch_id' => $main->id,
            'name' => 'Maria Santos',
            'email' => 'manager@lending.test',
            'password' => Hash::make('password123'),
            'must_change_password' => true,
            'role' => 'manager',
        ]);
        $collector = User::create([
            'organization_id' => $org->id,
            'branch_id' => $north->id,
            'name' => 'Juan dela Cruz',
            'email' => 'collector@lending.test',
            'password' => Hash::make('password123'),
            'must_change_password' => true,
            'role' => 'collector',
        ]);

        // ── Loan products ────────────────────────────────────────────
        $products = collect([
            ['name' => 'Salary Loan', 'interest_rate' => 36, 'interest_type' => 'flat', 'term_months' => 12, 'min_amount' => 5000, 'max_amount' => 150000, 'penalty_rate' => 0.1],
            ['name' => 'Business Loan', 'interest_rate' => 30, 'interest_type' => 'diminishing', 'term_months' => 18, 'min_amount' => 20000, 'max_amount' => 500000, 'penalty_rate' => 0.1],
            ['name' => 'Emergency Loan', 'interest_rate' => 42, 'interest_type' => 'flat', 'term_months' => 6, 'min_amount' => 3000, 'max_amount' => 50000, 'penalty_rate' => 0.15],
            ['name' => 'Agricultural Loan', 'interest_rate' => 24, 'interest_type' => 'flat', 'term_months' => 12, 'min_amount' => 10000, 'max_amount' => 200000, 'penalty_rate' => 0.08],
        ])->map(fn ($p) => LoanProduct::create([
            'organization_id' => $org->id,
            ...$p,
            'description' => $p['name'].' for qualified borrowers.',
        ]));

        // ── Borrowers ────────────────────────────────────────────────
        $names = [
            ['Jose', 'Rizal'], ['Ana', 'Magsaysay'], ['Pedro', 'Aquino'],
            ['Rosa', 'Villanueva'], ['Marco', 'Bautista'], ['Liza', 'Torres'],
            ['Emilio', 'Ramos'], ['Carmen', 'Flores'], ['Ramon', 'Santiago'],
            ['Nena', 'Garcia'], ['Felix', 'Domingo'], ['Teresa', 'Aquino'],
            ['Ricardo', 'Navarro'], ['Elena', 'Salazar'], ['Oscar', 'Padilla'],
        ];
        $borrowers = collect($names)->map(function ($n, $i) use ($org, $main, $north) {
            return Borrower::create([
                'organization_id' => $org->id,
                'branch_id' => $i % 3 === 0 ? $north->id : $main->id,
                'reference_no' => sprintf('BRW-%05d', $i + 1),
                'first_name' => $n[0],
                'middle_name' => fake('en_US')->lastName(),
                'last_name' => $n[1],
                'phone' => '09'.fake()->numerify('#########'),
                'email' => strtolower("{$n[0]}.{$n[1]}").'@example.com',
                'address' => fake('en_PH')->address() ?? 'Metro Manila',
                'status' => 'active',
            ]);
        });

        // ── Chart of accounts ────────────────────────────────────────
        $accounts = collect([
            ['1000', 'Cash on hand', 'asset', 45000],
            ['1010', 'Bank — BDO', 'asset', 120000],
            ['1100', 'Loans receivable', 'asset', 0],
            ['1200', 'Interest receivable', 'asset', 0],
            ['2000', 'Investor capital', 'equity', 0],  // funded by contribution journal entries
            ['3000', 'Retained earnings', 'equity', 0],
            ['4000', 'Interest income', 'income', 0],
            ['2100', 'Customer overpayments', 'liability', 0],
            ['4100', 'Penalty income', 'income', 0],
            ['4200', 'Recovery income', 'income', 0],
            ['5000', 'Operating expenses', 'expense', 0],
            ['5100', 'Bad debt expense', 'expense', 0],
        ])->map(fn ($a) => Account::create([
            'organization_id' => $org->id,
            'code' => $a[0], 'name' => $a[1], 'type' => $a[2], 'balance' => $a[3],
        ]));

        $cashAccount = $accounts->firstWhere('code', '1000');
        $expenseAccount = $accounts->firstWhere('code', '5000');

        // ── Loans: mix of active, settled, pending, overdue ─────────
        $loanSeq = 0;
        $makeLoan = function (Borrower $b, LoanProduct $p, float $principal, int $term, string $status, Carbon $createdAt) use ($org, &$loanSeq, $admin) {
            $loanSeq++;
            $interest = round(
                $p->interest_type === 'diminishing'
                    ? $principal * ($p->interest_rate / 100 / 12) * (($term + 1) / 2)
                    : $principal * ($p->interest_rate / 100) * ($term / 12),
                2,
            );
            $loan = Loan::create([
                'organization_id' => $org->id,
                'branch_id' => $b->branch_id,
                'borrower_id' => $b->id,
                'loan_product_id' => $p->id,
                'loan_no' => sprintf('LN-%s-%05d', $createdAt->format('y'), $loanSeq),
                'principal' => $principal,
                'interest_rate' => $p->interest_rate,
                'interest_type' => $p->interest_type,
                'penalty_rate' => $p->penalty_rate,
                'interest_amount' => $interest,
                'total_payable' => $principal + $interest,
                'outstanding_principal' => $status === 'settled' ? 0 : $principal,
                'outstanding_interest' => $status === 'settled' ? 0 : $interest,
                'term_months' => $term,
                'status' => $status,
                'disbursed_at' => in_array($status, ['active', 'settled', 'overdue']) ? $createdAt->toDateString() : null,
                'repayment_frequency' => 'monthly',
                'repayment_day_of_month' => $createdAt->day,
                'first_payment_date' => $this->monthlyScheduleDate($createdAt, 1)->toDateString(),
                'maturity_date' => in_array($status, ['active', 'settled', 'overdue'])
                    ? $this->monthlyScheduleDate($createdAt, $term)->toDateString()
                    : null,
                'approved_by' => in_array($status, ['active', 'settled', 'overdue']) ? $admin->id : null,
                'created_at' => $createdAt,
            ]);
            if (in_array($status, ['active', 'settled', 'overdue'])) {
                app(LoanSchedule::class);
                $this->seedSchedule($loan, $createdAt, $status === 'settled');
                $poster = app(AccountingPoster::class);
                $poster->postDisbursement($loan, $admin->id);
                if ($status === 'settled') {
                    $poster->postLegacySettlement($loan, $admin->id);
                }
            }

            return $loan;
        };

        $paymentService = app(PaymentService::class);

        // Active loans (some partially paid, some overdue)
        foreach ($borrowers->take(10) as $i => $b) {
            $p = $products[$i % $products->count()];
            $principal = [20000, 35000, 50000, 15000, 80000][$i % 5];
            $monthsAgo = [4, 6, 2, 8, 5][$i % 5];
            $status = in_array($i, [3, 7]) ? 'overdue' : 'active';
            $loan = $makeLoan($b, $p, $principal, $p->term_months, $status, now()->subMonths($monthsAgo));

            // Post a few real payments through the service so balances move.
            $payments = [1, 2, 3][$i % 3];
            for ($k = 0; $k < $payments; $k++) {
                try {
                    $per = round($loan->total_payable / $loan->term_months, 0);
                    $paymentService->post($loan->fresh(), [
                        'amount' => min($per, $loan->fresh()->outstanding_principal + $loan->fresh()->outstanding_interest),
                        'method' => ['cash', 'gcash', 'bank_transfer'][$k % 3],
                        'paid_at' => now()->subDays(rand(3, 60)),
                    ], $collector->id);
                } catch (\Throwable) {
                    // Skip when the loan is fully paid.
                }
            }
        }

        // Settled history loans
        foreach ($borrowers->slice(10, 3) as $i => $b) {
            $makeLoan($b, $products[$i % 4], 25000, 6, 'settled', now()->subMonths(14));
        }

        // Pending applications
        foreach ($borrowers->slice(13, 2) as $i => $b) {
            $makeLoan($b, $products[($i + 1) % 4], 40000, 12, 'pending', now()->subDays(3));
        }

        // ── Written-off loan demo: long-overdue, never paid ────────
        // Written off through the real service so journal entries,
        // blacklist automation, and audit fields are consistent.
        $woBorrower = $borrowers[12];
        $woLoan = $makeLoan($woBorrower, $products[2], 30000, 6, 'overdue', now()->subMonths(10));
        app(WriteOffService::class)->writeOff(
            $woLoan->fresh(),
            'Borrower unreachable for 4+ months; skip tracing unsuccessful.',
            $manager->id,
        );

        // ── Promise-to-pay demo records ────────────────────────────
        $overdueLoans = Loan::where('status', 'overdue')->take(2)->get();
        if ($overdueLoans->isNotEmpty()) {
            PromiseToPay::create([
                'organization_id' => $org->id,
                'loan_id' => $overdueLoans[0]->id,
                'borrower_id' => $overdueLoans[0]->borrower_id,
                'promised_date' => now()->addDays(3)->toDateString(),
                'amount' => 5000,
                'note' => 'Promised to pay after payday.',
                'status' => 'open',
                'created_by' => $collector->id,
            ]);
        }
        if ($overdueLoans->count() > 1) {
            PromiseToPay::create([
                'organization_id' => $org->id,
                'loan_id' => $overdueLoans[1]->id,
                'borrower_id' => $overdueLoans[1]->borrower_id,
                'promised_date' => now()->subDays(4)->toDateString(),
                'amount' => 3500,
                'note' => 'Said payment was coming via GCash — never arrived.',
                'status' => 'open',
                'created_by' => $collector->id,
            ]);
        }

        // ── Investors + capital + distributions ──────────────────────
        $investorData = [
            ['Roberto Lim', 400000, 'roberto.lim@example.com'],
            ['Grace Ong', 300000, 'grace.ong@example.com'],
            ['Daniel Yu', 200000, 'daniel.yu@example.com'],
            ['Sofia Chen', 100000, 'sofia.chen@example.com'],
        ];
        $totalCapital = array_sum(array_column($investorData, 1));
        $investors = collect($investorData)->map(function ($d) use ($org, $totalCapital, $admin) {
            $inv = Investor::create([
                'organization_id' => $org->id,
                'name' => $d[0],
                'email' => $d[2],
                'phone' => '09'.fake()->numerify('#########'),
                'status' => 'active',
                'total_capital' => $d[1],
                'share_percent' => round($d[1] / $totalCapital * 100, 2),
                'profit_earned' => 0,
            ]);
            $tx = CapitalTransaction::create([
                'organization_id' => $org->id,
                'investor_id' => $inv->id,
                'type' => 'contribution',
                'amount' => $d[1],
                'status' => 'posted',
                'transacted_at' => now()->subMonths(10),
                'recorded_by' => $admin->id,
            ]);
            app(AccountingPoster::class)
                ->postCapitalTransaction($tx, $inv, $admin->id);

            return $inv;
        });

        // Two past distributions
        foreach ([now()->subMonths(2)->format('Y-m'), now()->subMonth()->format('Y-m')] as $idx => $period) {
            $profit = 24000 + $idx * 4000;
            foreach ($investors as $inv) {
                $amount = round($profit * $inv->share_percent / 100, 2);
                $distribution = ProfitDistribution::create([
                    'organization_id' => $org->id,
                    'investor_id' => $inv->id,
                    'period' => $period,
                    'amount' => $amount,
                    'share_percent' => $inv->share_percent,
                    'status' => 'distributed',
                    'distributed_at' => now()->subMonths(2 - $idx)->endOfMonth(),
                ]);
                app(AccountingPoster::class)
                    ->postProfitDistribution($distribution, $inv, $admin->id);
                $inv->increment('profit_earned', $amount);
            }
        }

        // ── Expenses ─────────────────────────────────────────────────
        $expenseRows = [
            ['office', 'Office rent', 12000, 'Landlord Realty'],
            ['salary', 'Staff salaries', 45000, 'Payroll'],
            ['utilities', 'Electricity & water', 6500, 'Meralco/MWSS'],
            ['travel', 'Field collection fuel', 3200, 'Shell'],
            ['supplies', 'Office supplies', 1800, 'National Bookstore'],
            ['office', 'Internet', 2200, 'PLDT'],
        ];
        foreach ($expenseRows as $i => $e) {
            $expense = Expense::create([
                'organization_id' => $org->id,
                'branch_id' => $main->id,
                'category' => $e[0],
                'description' => $e[1],
                'amount' => $e[2],
                'vendor' => $e[3],
                'date' => now()->subDays(rand(2, 28)),
                'recorded_by' => $manager->id,
            ]);
            app(AccountingPoster::class)->postExpense($expense, $manager->id);
        }

        // ── Bank accounts ────────────────────────────────────────────
        BankAccount::create([
            'organization_id' => $org->id,
            'bank_name' => 'BDO Unibank',
            'account_name' => 'Sample Lending Corp. — Operating',
            'account_no' => '005280123456',
            'balance' => 120000,
            'last_reconciled_at' => now()->subDays(10),
        ]);
        BankAccount::create([
            'organization_id' => $org->id,
            'bank_name' => 'UnionBank',
            'account_name' => 'Sample Lending Corp. — Collections',
            'account_no' => '102940011223',
            'balance' => 68500,
            'last_reconciled_at' => now()->subDays(24),
        ]);

        // ── Settings rows ────────────────────────────────────────────
        DB::table('settings')->insert([
            ['organization_id' => $org->id, 'section' => 'loan', 'values' => json_encode(['default_term_months' => 12, 'max_principal' => 500000, 'min_principal' => 3000]), 'created_at' => now(), 'updated_at' => now()],
            ['organization_id' => $org->id, 'section' => 'interest', 'values' => json_encode(['default_rate' => 30, 'computation_method' => 'flat']), 'created_at' => now(), 'updated_at' => now()],
            ['organization_id' => $org->id, 'section' => 'penalty', 'values' => json_encode(['daily_rate' => 0.1, 'grace_days' => 3, 'cap_percent' => 25, 'basis' => 'installment']), 'created_at' => now(), 'updated_at' => now()],
            ['organization_id' => $org->id, 'section' => 'discount', 'values' => json_encode(['early_settlement_percent' => 5, 'max_discount' => 10000]), 'created_at' => now(), 'updated_at' => now()],
            ['organization_id' => $org->id, 'section' => 'subscription', 'values' => json_encode(['plan' => 'Growth', 'status' => 'active', 'renews_at' => now()->addMonths(3)->toDateString(), 'seats_total' => 15]), 'created_at' => now(), 'updated_at' => now()],
        ]);

        // ── Sample notifications ─────────────────────────────────────
        DB::table('notifications')->insert([
            [
                'id' => (string) Str::uuid(),
                'type' => 'App\\Notifications\\SystemNotice',
                'notifiable_type' => User::class,
                'notifiable_id' => $admin->id,
                'data' => json_encode(['title' => 'Welcome to Lending', 'body' => 'Your workspace is ready — demo data loaded.', 'type' => 'info']),
                'read_at' => null,
                'created_at' => now(),
                'updated_at' => now(),
            ],
            [
                'id' => (string) Str::uuid(),
                'type' => 'App\\Notifications\\SystemNotice',
                'notifiable_type' => User::class,
                'notifiable_id' => $admin->id,
                'data' => json_encode(['title' => 'Collections due', 'body' => 'Review today\'s due list before field work.', 'type' => 'warning']),
                'read_at' => null,
                'created_at' => now(),
                'updated_at' => now(),
            ],
        ]);
    }

    /**
     * Seed an amortization schedule; settled loans get fully paid rows,
     * active loans get a mix of paid/open/overdue installments.
     */
    private function seedSchedule(Loan $loan, Carbon $start, bool $settled): void
    {
        $months = $loan->term_months;
        $principalPer = round($loan->principal / $months, 2);
        $interestPer = round($loan->interest_amount / $months, 2);
        $balance = (float) $loan->principal;

        for ($i = 1; $i <= $months; $i++) {
            $principal = $i === $months ? round($balance, 2) : $principalPer;
            $due = $this->monthlyScheduleDate($start, $i);
            $pastDue = $due->isPast();
            $amountDue = $principal + $interestPer;

            if ($settled) {
                $paid = $amountDue;
                $status = 'paid';
            } elseif ($pastDue && $i <= ($months - 3)) {
                $paid = $amountDue;
                $status = 'paid';
            } else {
                $paid = 0;
                $status = $pastDue ? 'overdue' : 'pending';
            }

            LoanSchedule::create([
                'loan_id' => $loan->id,
                'installment_no' => $i,
                'due_date' => $due->toDateString(),
                'amount_due' => $amountDue,
                'principal_due' => $principal,
                'interest_due' => $interestPer,
                'amount_paid' => $paid,
                'status' => $status,
            ]);
            $balance = round($balance - $principal, 2);
        }
    }

    private function monthlyScheduleDate(Carbon $start, int $monthOffset): Carbon
    {
        $month = $start->copy()
            ->startOfMonth()
            ->addMonthsNoOverflow($monthOffset);

        return $month->day(min($start->day, $month->daysInMonth));
    }
}
