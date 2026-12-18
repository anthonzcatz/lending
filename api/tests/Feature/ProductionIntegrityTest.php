<?php

namespace Tests\Feature;

use App\Models\Account;
use App\Models\BankAccount;
use App\Models\Branch;
use App\Models\Investor;
use App\Models\LoanProduct;
use App\Models\Payment;
use App\Models\User;
use App\Services\LoanService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class ProductionIntegrityTest extends TestCase
{
    use RefreshDatabase;

    public function test_payment_idempotency_key_returns_the_original_payment_without_double_posting(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower);

        Sanctum::actingAs($user);
        $payload = [
            'loan_id' => $loan->id,
            'amount' => 100,
            'method' => 'cash',
            'idempotency_key' => 'retry-payment-001',
        ];

        $first = $this->postJson('/api/v1/payments', $payload)->assertCreated();
        $second = $this->postJson('/api/v1/payments', $payload)->assertCreated();

        $this->assertSame($first->json('data.id'), $second->json('data.id'));
        $this->assertSame(1, Payment::withoutGlobalScopes()->where('loan_id', $loan->id)->count());
        $this->assertSame(0.0, (float) $loan->fresh()->outstanding_interest);
        $this->assertSame(1000.0, (float) $loan->fresh()->outstanding_principal);
    }

    public function test_settlement_posts_a_real_payment_and_marks_the_loan_settled(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower);

        Sanctum::actingAs($user);
        $this->postJson("/api/v1/loans/{$loan->id}/settle", [
            'amount' => 1100,
            'method' => 'cash',
            'idempotency_key' => 'settle-001',
        ])->assertOk();

        $this->assertSame('settled', $loan->fresh()->status);
        $this->assertDatabaseHas('payments', [
            'loan_id' => $loan->id,
            'amount' => 1100,
            'status' => 'posted',
            'idempotency_key' => 'settle-001',
        ]);
        $this->assertDatabaseHas('journal_entries', [
            'organization_id' => $organization->id,
            'source_type' => Payment::class,
        ]);
    }

    public function test_document_numbers_continue_from_the_highest_existing_suffix(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $existingBorrower = $this->makeBorrower($organization);
        $existingBorrower->update(['reference_no' => 'BRW-00042']);

        Sanctum::actingAs($user);
        $borrowerResponse = $this->postJson('/api/v1/borrowers', [
            'first_name' => 'Sequence',
            'last_name' => 'Borrower',
            'phone' => '09170000000',
        ])->assertCreated();

        $this->assertSame('BRW-00043', $borrowerResponse->json('data.reference_no'));

        $product = LoanProduct::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Standard',
            'interest_rate' => 10,
            'interest_type' => 'flat',
            'term_months' => 1,
            'min_amount' => 1,
            'max_amount' => 100000,
            'penalty_rate' => 0,
            'is_active' => true,
        ]);
        $year = now()->format('y');
        $this->makeLoan($organization, $existingBorrower, [
            'loan_no' => "LN-{$year}-00042",
        ]);

        $loanResponse = $this->postJson('/api/v1/loans', [
            'borrower_id' => $existingBorrower->id,
            'loan_product_id' => $product->id,
            'principal' => 1000,
            'term_months' => 1,
        ])->assertCreated();

        $this->assertSame("LN-{$year}-00043", $loanResponse->json('data.loan_no'));
    }

    public function test_receipt_numbers_continue_from_the_highest_existing_suffix(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower);
        $year = now()->format('Y');
        Payment::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'loan_id' => $loan->id,
            'borrower_id' => $borrower->id,
            'receipt_no' => "RCPT-{$year}-000042",
            'amount' => 1,
            'method' => 'cash',
            'status' => 'posted',
            'paid_at' => now(),
        ]);

        Sanctum::actingAs($user);
        $response = $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 100,
            'method' => 'cash',
        ])->assertCreated();

        $this->assertSame("RCPT-{$year}-000043", $response->json('data.receipt_no'));
    }

    public function test_branch_restricted_collector_only_sees_their_branch_in_due_collections(): void
    {
        $organization = $this->makeOrganization();
        $branchA = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch A',
            'is_main' => true,
        ]);
        $branchB = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch B',
            'is_main' => false,
        ]);
        $collector = $this->makeUser($organization, 'collector');
        $collector->update(['branch_id' => $branchA->id]);

        $borrowerA = $this->makeBorrower($organization);
        $borrowerA->update(['branch_id' => $branchA->id]);
        $loanA = $this->makeLoan($organization, $borrowerA, [
            'branch_id' => $branchA->id,
            'loan_no' => 'BRANCH-A-001',
        ]);
        $this->makeSchedule($loanA, ['due_date' => now()->toDateString()]);

        $borrowerB = $this->makeBorrower($organization);
        $borrowerB->update(['branch_id' => $branchB->id]);
        $loanB = $this->makeLoan($organization, $borrowerB, [
            'branch_id' => $branchB->id,
            'loan_no' => 'BRANCH-B-001',
        ]);
        $this->makeSchedule($loanB, ['due_date' => now()->toDateString()]);

        Sanctum::actingAs($collector);
        $response = $this->getJson('/api/v1/collections/due?due=today')->assertOk();

        $this->assertSame(
            ['BRANCH-A-001'],
            collect($response->json('data'))->pluck('loan_no')->all(),
        );
    }

    public function test_branch_restricted_borrower_creation_is_forced_to_the_users_branch(): void
    {
        $organization = $this->makeOrganization();
        $branchA = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch A',
            'is_main' => true,
        ]);
        $branchB = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch B',
            'is_main' => false,
        ]);
        $manager = $this->makeUser($organization, 'manager');
        $manager->update(['branch_id' => $branchA->id]);

        Sanctum::actingAs($manager);
        $created = $this->postJson('/api/v1/borrowers', [
            'first_name' => 'Assigned',
            'last_name' => 'Borrower',
            'phone' => '09170000000',
        ])->assertCreated();

        $this->assertSame($branchA->id, (int) $created->json('data.branch_id'));

        $this->postJson('/api/v1/borrowers', [
            'first_name' => 'Wrong',
            'last_name' => 'Branch',
            'phone' => '09170000000',
            'branch_id' => $branchB->id,
        ])->assertUnprocessable();
    }

    public function test_branch_notifications_are_not_sent_to_collectors_in_other_branches(): void
    {
        $organization = $this->makeOrganization();
        $branchA = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch A',
            'is_main' => true,
        ]);
        $branchB = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch B',
            'is_main' => false,
        ]);
        $admin = $this->makeUser($organization, 'admin');
        $collectorA = $this->makeUser($organization, 'collector');
        $collectorA->update(['branch_id' => $branchA->id]);
        $collectorB = $this->makeUser($organization, 'collector');
        $collectorB->update(['branch_id' => $branchB->id]);

        $borrower = $this->makeBorrower($organization);
        $borrower->update(['branch_id' => $branchB->id]);
        $loan = $this->makeLoan($organization, $borrower, [
            'branch_id' => $branchB->id,
        ]);

        Sanctum::actingAs($admin);
        $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 100,
            'method' => 'cash',
        ])->assertCreated();

        $notifiedIds = DB::table('notifications')
            ->where('notifiable_type', User::class)
            ->pluck('notifiable_id')
            ->map(fn ($id) => (int) $id)
            ->unique()
            ->values();

        $this->assertTrue($notifiedIds->contains((int) $admin->id));
        $this->assertTrue($notifiedIds->contains((int) $collectorB->id));
        $this->assertFalse($notifiedIds->contains((int) $collectorA->id));
    }

    public function test_analytics_dashboard_excludes_other_organizations_from_schedule_joins(): void
    {
        $organization = $this->makeOrganization('Own Lending');
        $otherOrganization = $this->makeOrganization('Other Lending');
        $user = $this->makeUser($organization);

        $ownLoan = $this->makeLoan($organization, $this->makeBorrower($organization));
        $this->makeSchedule($ownLoan, [
            'due_date' => now()->toDateString(),
            'amount_due' => 100,
            'amount_paid' => 0,
        ]);
        $otherLoan = $this->makeLoan($otherOrganization, $this->makeBorrower($otherOrganization));
        $this->makeSchedule($otherLoan, [
            'due_date' => now()->subDay()->toDateString(),
            'amount_due' => 900,
            'amount_paid' => 0,
        ]);

        Sanctum::actingAs($user);
        $response = $this->getJson('/api/v1/analytics/dashboard')->assertOk();
        $kpis = collect($response->json('data.kpis'))->keyBy('key');

        $this->assertSame(100.0, (float) $kpis['expected_collections']['value']);
        $this->assertSame(0.0, (float) $kpis['overdue_balance']['value']);
    }

    public function test_profit_distribution_cannot_be_posted_twice_for_the_same_period(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        Investor::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Investor One',
            'status' => 'active',
            'total_capital' => 1000,
            'share_percent' => 100,
            'profit_earned' => 0,
        ]);

        Sanctum::actingAs($user);
        $payload = ['period' => '2026-12', 'total_profit' => 500];
        $this->postJson('/api/v1/profit-distributions', $payload)->assertCreated();
        $this->postJson('/api/v1/profit-distributions', $payload)->assertUnprocessable();

        $this->assertSame(1, DB::table('profit_distributions')->count());
    }

    public function test_forced_password_change_blocks_operational_routes_but_allows_password_update(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $user->update(['must_change_password' => true]);

        Sanctum::actingAs($user);
        $this->getJson('/api/v1/loans')->assertStatus(409);
        $this->getJson('/api/v1/auth/me')->assertOk();
        $this->postJson('/api/v1/auth/password', [
            'current_password' => 'password',
            'password' => 'new-secure-password1',
            'password_confirmation' => 'new-secure-password1',
        ])->assertOk();

        $this->assertFalse((bool) $user->fresh()->must_change_password);
    }

    public function test_branch_restricted_user_management_is_limited_to_the_same_branch(): void
    {
        $organization = $this->makeOrganization();
        $branchA = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch A',
            'is_main' => true,
        ]);
        $branchB = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch B',
            'is_main' => false,
        ]);
        $manager = $this->makeUser($organization, 'manager');
        $manager->update(['branch_id' => $branchA->id]);
        $sameBranchUser = $this->makeUser($organization, 'collector');
        $sameBranchUser->update(['branch_id' => $branchA->id]);
        $otherBranchUser = $this->makeUser($organization, 'collector');
        $otherBranchUser->update(['branch_id' => $branchB->id]);

        Sanctum::actingAs($manager);
        $listedIds = collect($this->getJson('/api/v1/users')->assertOk()->json('data'))
            ->pluck('id');
        $this->assertTrue($listedIds->contains((int) $manager->id));
        $this->assertTrue($listedIds->contains((int) $sameBranchUser->id));
        $this->assertFalse($listedIds->contains((int) $otherBranchUser->id));

        $created = $this->postJson('/api/v1/users', [
            'name' => 'Branch Collector',
            'email' => 'branch-collector@example.com',
            'password' => 'temporary-password1',
            'role' => 'collector',
        ])->assertCreated();
        $this->assertSame($branchA->id, (int) $created->json('data.branch_id'));

        $this->postJson('/api/v1/users', [
            'name' => 'Wrong Branch',
            'email' => 'wrong-branch@example.com',
            'password' => 'temporary-password1',
            'role' => 'collector',
            'branch_id' => $branchB->id,
        ])->assertUnprocessable();

        $this->putJson("/api/v1/users/{$otherBranchUser->id}", [
            'name' => 'Should Not Update',
        ])->assertNotFound();
    }

    public function test_investor_capital_updates_recompute_shares_and_reject_overdraws(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $investor = Investor::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Investor One',
            'status' => 'active',
            'total_capital' => 100,
            'share_percent' => 50,
        ]);
        Investor::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Investor Two',
            'status' => 'active',
            'total_capital' => 100,
            'share_percent' => 50,
        ]);

        Sanctum::actingAs($user);
        $this->postJson("/api/v1/investors/{$investor->id}/capital", [
            'type' => 'withdrawal',
            'amount' => 150,
        ])->assertUnprocessable();

        $this->postJson("/api/v1/investors/{$investor->id}/capital", [
            'type' => 'contribution',
            'amount' => 100,
        ])->assertCreated();

        $this->assertSame(200.0, (float) $investor->fresh()->total_capital);
        $shares = Investor::withoutGlobalScopes()
            ->where('organization_id', $organization->id)
            ->pluck('share_percent');
        $this->assertEqualsWithDelta(100.0, (float) $shares->sum(), 0.01);
    }

    public function test_sync_revision_changes_when_shared_operational_data_changes(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $loan = $this->makeLoan($organization, $this->makeBorrower($organization));

        Sanctum::actingAs($user);
        $first = $this->getJson('/api/v1/sync/status')
            ->assertOk()
            ->json('data.revision');

        $loan->touch();

        $second = $this->getJson('/api/v1/sync/status')
            ->assertOk()
            ->json('data.revision');

        $this->assertNotSame($first, $second);

        $user->update(['name' => 'Updated User']);
        $third = $this->getJson('/api/v1/sync/status')
            ->assertOk()
            ->json('data.revision');
        $this->assertNotSame($second, $third);

        $organization->update(['name' => 'Updated Lending']);
        $fourth = $this->getJson('/api/v1/sync/status')
            ->assertOk()
            ->json('data.revision');
        $this->assertNotSame($third, $fourth);
    }

    public function test_loan_application_enforces_product_amount_limits(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        $product = LoanProduct::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Limited',
            'interest_rate' => 10,
            'interest_type' => 'flat',
            'term_months' => 12,
            'min_amount' => 1000,
            'max_amount' => 5000,
            'penalty_rate' => 0,
            'is_active' => true,
        ]);

        Sanctum::actingAs($user);
        $this->postJson('/api/v1/loans', [
            'borrower_id' => $borrower->id,
            'loan_product_id' => $product->id,
            'principal' => 500,
            'term_months' => 12,
        ])->assertUnprocessable();
        $this->postJson('/api/v1/loans', [
            'borrower_id' => $borrower->id,
            'loan_product_id' => $product->id,
            'principal' => 6000,
            'term_months' => 12,
        ])->assertUnprocessable();
        $this->postJson('/api/v1/loans', [
            'borrower_id' => $borrower->id,
            'loan_product_id' => $product->id,
            'principal' => 3000,
            'term_months' => 12,
        ])->assertCreated();
    }

    public function test_payment_idempotency_key_cannot_be_reused_for_a_different_loan(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        $firstLoan = $this->makeLoan($organization, $borrower);
        $secondLoan = $this->makeLoan($organization, $borrower);

        Sanctum::actingAs($user);
        $payload = [
            'amount' => 100,
            'method' => 'cash',
            'idempotency_key' => 'shared-retry-key',
        ];
        $this->postJson('/api/v1/payments', $payload + [
            'loan_id' => $firstLoan->id,
        ])->assertCreated();
        $this->postJson('/api/v1/payments', $payload + [
            'loan_id' => $secondLoan->id,
        ])->assertUnprocessable();

        $this->assertSame(1, Payment::withoutGlobalScopes()
            ->where('idempotency_key', 'shared-retry-key')
            ->count());
    }

    public function test_payments_and_reversals_refresh_loan_delinquency_status(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower);
        $this->makeSchedule($loan, [
            'due_date' => now()->subDay()->toDateString(),
            'amount_due' => 1100,
            'principal_due' => 1000,
            'interest_due' => 100,
            'amount_paid' => 0,
        ]);

        Sanctum::actingAs($user);
        $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 100,
            'method' => 'cash',
        ])->assertCreated();
        $this->assertSame('overdue', $loan->fresh()->status);

        $settling = $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 1000,
            'method' => 'cash',
        ])->assertCreated();
        $this->assertSame('settled', $loan->fresh()->status);

        $this->postJson('/api/v1/payments/'.$settling->json('data.id').'/reverse', [
            'reason' => 'Posted to the wrong account',
        ])->assertOk();
        $this->assertSame('overdue', $loan->fresh()->status);
    }

    public function test_payment_before_restructure_cannot_be_reversed_into_closed_schedule(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower);
        $this->makeSchedule($loan, [
            'amount_due' => 1100,
            'amount_paid' => 0,
        ]);

        Sanctum::actingAs($user);
        $paymentId = $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 100,
            'method' => 'cash',
            'paid_at' => now()->subDay()->toDateString(),
        ])->assertCreated()->json('data.id');

        app(LoanService::class)->restructure(
            $loan->fresh(),
            2,
            12,
            'Extend repayment term',
        );

        $this->postJson("/api/v1/payments/{$paymentId}/reverse", [
            'reason' => 'Attempted correction after restructure',
        ])->assertUnprocessable();
        $this->assertSame('posted', Payment::withoutGlobalScopes()->findOrFail($paymentId)->status);
    }

    public function test_profit_distribution_allocates_the_exact_total_and_validates_period_month(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        foreach ([33.333, 33.333, 33.334] as $index => $share) {
            Investor::withoutGlobalScopes()->create([
                'organization_id' => $organization->id,
                'name' => 'Investor '.($index + 1),
                'status' => 'active',
                'total_capital' => 1000,
                'share_percent' => $share,
                'profit_earned' => 0,
            ]);
        }

        Sanctum::actingAs($user);
        $this->postJson('/api/v1/profit-distributions', [
            'period' => '2026-13',
            'total_profit' => 100.01,
        ])->assertUnprocessable();
        $this->postJson('/api/v1/profit-distributions', [
            'period' => '2026-12',
            'total_profit' => 100.01,
        ])->assertCreated();

        $amounts = DB::table('profit_distributions')->pluck('amount')->map(fn ($amount) => (float) $amount);
        $this->assertCount(3, $amounts);
        $this->assertSame(100.01, round($amounts->sum(), 2));
    }

    public function test_bank_reconciliation_is_idempotent_and_reversal_updates_bank_balance(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $bank = BankAccount::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'bank_name' => 'Operating Bank',
            'account_name' => 'Main',
            'account_no' => '001',
            'balance' => 0,
        ]);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower);

        Sanctum::actingAs($user);
        $paymentId = $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 100,
            'method' => 'bank_transfer',
        ])->assertCreated()->json('data.id');

        $clearing = fn (): float => (float) Account::withoutGlobalScopes()
            ->where('organization_id', $organization->id)
            ->where('code', '1005')
            ->value('balance');
        $cashInBank = fn (): float => (float) Account::withoutGlobalScopes()
            ->where('organization_id', $organization->id)
            ->where('code', '1010')
            ->value('balance');

        $this->assertSame(100.0, $clearing());
        $this->assertSame(0.0, $cashInBank());

        $this->postJson("/api/v1/accounting/bank-accounts/{$bank->id}/reconciliation/{$paymentId}")
            ->assertOk();
        $this->assertSame(100.0, (float) $bank->fresh()->balance);
        $this->assertSame(0.0, $clearing());
        $this->assertSame(100.0, $cashInBank());

        $this->postJson("/api/v1/accounting/bank-accounts/{$bank->id}/reconciliation/{$paymentId}")
            ->assertOk();
        $this->assertSame(100.0, (float) $bank->fresh()->balance);
        $this->assertSame(100.0, $cashInBank());

        $this->postJson("/api/v1/payments/{$paymentId}/reverse", [
            'reason' => 'Bank transfer was not actually received',
        ])->assertOk();
        $this->assertSame(0.0, (float) $bank->fresh()->balance);
        $this->assertSame(0.0, $clearing());
        $this->assertSame(0.0, $cashInBank());

        $this->postJson("/api/v1/accounting/bank-accounts/{$bank->id}/reconciliation/{$paymentId}")
            ->assertUnprocessable();
    }

    public function test_fifo_payment_reversal_rolls_back_the_exact_installments_it_paid(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower);
        $first = $this->makeSchedule($loan, [
            'installment_no' => 1,
            'due_date' => now()->addMonth()->toDateString(),
            'amount_due' => 550,
            'principal_due' => 500,
            'interest_due' => 50,
        ]);
        $second = $this->makeSchedule($loan, [
            'installment_no' => 2,
            'due_date' => now()->addMonths(2)->toDateString(),
            'amount_due' => 550,
            'principal_due' => 500,
            'interest_due' => 50,
        ]);

        Sanctum::actingAs($user);
        $firstPaymentId = $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 550,
            'method' => 'cash',
        ])->assertCreated()->json('data.id');
        $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 550,
            'method' => 'cash',
        ])->assertCreated();

        $this->assertSame('settled', $loan->fresh()->status);
        $this->assertSame('paid', $first->fresh()->status);
        $this->assertSame('paid', $second->fresh()->status);

        $this->postJson("/api/v1/payments/{$firstPaymentId}/reverse", [
            'reason' => 'Correcting the first receipt only',
        ])->assertOk();

        $this->assertSame(0.0, (float) $first->fresh()->amount_paid);
        $this->assertSame('pending', $first->fresh()->status);
        $this->assertSame(550.0, (float) $second->fresh()->amount_paid);
        $this->assertSame('paid', $second->fresh()->status);
        $this->assertSame('active', $loan->fresh()->status);
    }

    public function test_manual_journal_uses_credit_normal_account_balances_and_ledger_signs(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $cash = Account::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'code' => '1000',
            'name' => 'Cash on hand',
            'type' => 'asset',
            'balance' => 0,
        ]);
        $capital = Account::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'code' => '2000',
            'name' => 'Investor capital',
            'type' => 'equity',
            'balance' => 0,
        ]);

        $inactive = Account::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'code' => '1999',
            'name' => 'Inactive cash',
            'type' => 'asset',
            'balance' => 0,
            'is_active' => false,
        ]);

        Sanctum::actingAs($user);
        $this->postJson('/api/v1/accounting/journal-entries', [
            'date' => now()->toDateString(),
            'description' => 'Inactive account posting',
            'debit_account_id' => $inactive->id,
            'credit_account_id' => $capital->id,
            'amount' => 250,
        ])->assertUnprocessable();

        $this->postJson('/api/v1/accounting/journal-entries', [
            'date' => now()->toDateString(),
            'description' => 'Opening capital',
            'debit_account_id' => $cash->id,
            'credit_account_id' => $capital->id,
            'amount' => 250,
        ])->assertCreated();

        $this->assertSame(250.0, (float) $cash->fresh()->balance);
        $this->assertSame(250.0, (float) $capital->fresh()->balance);

        $ledger = $this->getJson("/api/v1/accounting/accounts/{$capital->id}/ledger")
            ->assertOk();
        $this->assertSame(250.0, (float) $ledger->json('data.0.running_balance'));
    }

    public function test_payment_rejects_future_dates_and_sub_cent_amounts(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower);

        Sanctum::actingAs($user);
        $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 100,
            'method' => 'cash',
            'paid_at' => now()->addDay()->toDateString(),
        ])->assertUnprocessable();
        $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 100.001,
            'method' => 'cash',
        ])->assertUnprocessable();

        $this->assertDatabaseMissing('payments', [
            'loan_id' => $loan->id,
        ]);
    }

    public function test_available_cash_counts_a_reconciled_bank_transfer_only_once(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $bank = BankAccount::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'bank_name' => 'Operating Bank',
            'account_name' => 'Main',
            'account_no' => '001',
            'balance' => 0,
        ]);
        $loan = $this->makeLoan($organization, $this->makeBorrower($organization));

        Sanctum::actingAs($user);
        $paymentId = $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 100,
            'method' => 'bank_transfer',
        ])->assertCreated()->json('data.id');
        $this->postJson("/api/v1/accounting/bank-accounts/{$bank->id}/reconciliation/{$paymentId}")
            ->assertOk();

        $dashboard = $this->getJson('/api/v1/analytics/dashboard')->assertOk();
        $kpis = collect($dashboard->json('data.kpis'))->keyBy('key');
        $this->assertSame(100.0, (float) $kpis['available_cash']['value']);

        $position = $this->getJson('/api/v1/accounting/cash-position')->assertOk();
        $this->assertSame(100.0, (float) $position->json('data.available_cash'));
        $this->assertSame(100.0, (float) $position->json('data.bank_total'));
        $this->assertSame(100.0, (float) $position->json('data.bank_ledger_balance'));
    }

    public function test_expense_auto_provisions_operating_expense_account_and_void_reverses_it(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);

        Sanctum::actingAs($user);
        $expenseId = $this->postJson('/api/v1/expenses', [
            'category' => 'office',
            'amount' => 25,
            'date' => now()->toDateString(),
            'description' => 'Office supplies',
        ])->assertCreated()->json('data.id');

        $balance = fn (string $code): float => (float) Account::withoutGlobalScopes()
            ->where('organization_id', $organization->id)
            ->where('code', $code)
            ->value('balance');
        $this->assertSame(25.0, $balance('5000'));
        $this->assertSame(-25.0, $balance('1000'));

        $this->postJson("/api/v1/expenses/{$expenseId}/void", [
            'reason' => 'Entered twice',
        ])->assertOk();
        $this->assertSame(0.0, $balance('5000'));
        $this->assertSame(0.0, $balance('1000'));
    }

    public function test_transferring_a_borrower_branch_transfers_their_loans_and_payments_atomically(): void
    {
        $organization = $this->makeOrganization();
        $admin = $this->makeUser($organization, 'admin');
        $branchA = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch A',
            'is_main' => true,
        ]);
        $branchB = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch B',
            'is_main' => false,
        ]);
        $borrower = $this->makeBorrower($organization);
        $borrower->update(['branch_id' => $branchA->id]);
        $loan = $this->makeLoan($organization, $borrower, [
            'branch_id' => $branchA->id,
        ]);

        Sanctum::actingAs($admin);
        $paymentId = $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 100,
            'method' => 'cash',
        ])->assertCreated()->json('data.id');

        $this->putJson("/api/v1/borrowers/{$borrower->id}", [
            'branch_id' => $branchB->id,
        ])->assertOk();

        $this->assertSame($branchB->id, (int) $borrower->fresh()->branch_id);
        $this->assertSame($branchB->id, (int) $loan->fresh()->branch_id);
        $this->assertSame(
            $branchB->id,
            (int) Payment::withoutGlobalScopes()->findOrFail($paymentId)->branch_id,
        );
    }

    public function test_profitability_report_counts_only_disbursed_loans_in_the_selected_period(): void
    {
        $organization = $this->makeOrganization();
        $admin = $this->makeUser($organization, 'admin');
        $borrower = $this->makeBorrower($organization);

        $this->makeLoan($organization, $borrower, [
            'principal' => 1000,
            'interest_amount' => 100,
            'status' => 'active',
            'disbursed_at' => '2026-12-10',
        ]);
        $this->makeLoan($organization, $borrower, [
            'principal' => 5000,
            'interest_amount' => 500,
            'status' => 'pending',
            'disbursed_at' => null,
        ]);
        $this->makeLoan($organization, $borrower, [
            'principal' => 7000,
            'interest_amount' => 700,
            'status' => 'rejected',
            'disbursed_at' => null,
        ]);
        $this->makeLoan($organization, $borrower, [
            'principal' => 3000,
            'interest_amount' => 300,
            'status' => 'settled',
            'disbursed_at' => '2025-12-10',
        ]);

        Sanctum::actingAs($admin);
        $response = $this->getJson(
            '/api/v1/reports/profitability?from=2026-12-01&to=2026-12-31',
        )->assertOk();

        $this->assertSame(1000.0, (float) $response->json('data.summary.Total disbursed'));
        $this->assertSame(100.0, (float) $response->json('data.summary.Total expected interest'));
        $this->assertSame(1, (int) $response->json('data.summary.Portfolio size'));
    }

    public function test_pending_loan_rejection_records_the_reason(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $loan = $this->makeLoan($organization, $this->makeBorrower($organization), [
            'status' => 'pending',
            'notes' => 'Initial note',
        ]);

        Sanctum::actingAs($user);
        $this->postJson("/api/v1/loans/{$loan->id}/reject", [
            'reason' => 'Incomplete requirements',
        ])->assertOk();

        $loan->refresh();
        $this->assertSame('rejected', $loan->status);
        $this->assertStringContainsString('Rejected: Incomplete requirements', (string) $loan->notes);
    }

    public function test_audit_update_diff_preserves_before_and_after_values(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        $borrower->update(['first_name' => 'Before']);

        Sanctum::actingAs($user);
        $this->putJson("/api/v1/borrowers/{$borrower->id}", [
            'first_name' => 'After',
        ])->assertOk();

        $meta = DB::table('activity_logs')
            ->where('action', 'borrower.updated')
            ->where('subject_id', $borrower->id)
            ->latest('id')
            ->value('meta');
        $changes = json_decode((string) $meta, true)['changes'] ?? [];

        $this->assertSame('Before', $changes['first_name']['from'] ?? null);
        $this->assertSame('After', $changes['first_name']['to'] ?? null);
    }
}
