<?php

namespace Tests\Feature;

use App\Models\BankAccount;
use App\Models\Branch;
use App\Models\LoanProduct;
use App\Models\Payment;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class SecurityBoundaryTest extends TestCase
{
    use RefreshDatabase;

    public function test_collection_dashboard_does_not_include_other_organizations(): void
    {
        $organization = $this->makeOrganization('Own Lending');
        $otherOrganization = $this->makeOrganization('Other Lending');
        $user = $this->makeUser($organization);

        $ownBorrower = $this->makeBorrower($organization);
        $ownLoan = $this->makeLoan($organization, $ownBorrower);
        $this->makeSchedule($ownLoan, [
            'due_date' => now()->toDateString(),
            'amount_due' => 100,
            'amount_paid' => 0,
        ]);

        $otherBorrower = $this->makeBorrower($otherOrganization);
        $otherLoan = $this->makeLoan($otherOrganization, $otherBorrower);
        $this->makeSchedule($otherLoan, [
            'due_date' => now()->toDateString(),
            'amount_due' => 900,
            'amount_paid' => 0,
        ]);

        Sanctum::actingAs($user);
        $response = $this->getJson('/api/v1/collections/dashboard');

        $response->assertOk();
        $this->assertSame(1.0, (float) $response->json('data.kpis.0.value'));
        $this->assertSame(100.0, (float) $response->json('data.kpis.1.value'));
    }

    public function test_bank_reconciliation_does_not_include_other_organizations(): void
    {
        $organization = $this->makeOrganization('Own Lending');
        $otherOrganization = $this->makeOrganization('Other Lending');
        $user = $this->makeUser($organization);
        $bankAccount = BankAccount::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'bank_name' => 'Own Bank',
            'account_name' => 'Operating',
            'account_no' => '001',
            'balance' => 0,
        ]);

        $ownBorrower = $this->makeBorrower($organization);
        $ownLoan = $this->makeLoan($organization, $ownBorrower);
        Payment::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'loan_id' => $ownLoan->id,
            'borrower_id' => $ownBorrower->id,
            'receipt_no' => 'OWN-001',
            'amount' => 100,
            'method' => 'bank_transfer',
            'status' => 'posted',
            'paid_at' => now(),
        ]);

        $otherBorrower = $this->makeBorrower($otherOrganization);
        $otherLoan = $this->makeLoan($otherOrganization, $otherBorrower);
        Payment::withoutGlobalScopes()->create([
            'organization_id' => $otherOrganization->id,
            'loan_id' => $otherLoan->id,
            'borrower_id' => $otherBorrower->id,
            'receipt_no' => 'OTHER-001',
            'amount' => 900,
            'method' => 'bank_transfer',
            'status' => 'posted',
            'paid_at' => now(),
        ]);

        Sanctum::actingAs($user);
        $response = $this->getJson(
            "/api/v1/accounting/bank-accounts/{$bankAccount->id}/reconciliation",
        );

        $response->assertOk();
        $this->assertSame(
            ['OWN-001'],
            collect($response->json('data'))->pluck('reference')->all(),
        );
    }

    public function test_staff_cannot_record_payments(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization, 'staff');
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower);

        Sanctum::actingAs($user);
        $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 100,
            'method' => 'cash',
        ])->assertForbidden();

        $this->assertDatabaseMissing('payments', [
            'loan_id' => $loan->id,
        ]);
    }

    public function test_staff_cannot_create_loans(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization, 'staff');

        Sanctum::actingAs($user);
        $this->postJson('/api/v1/loans', [])->assertForbidden();

        $this->assertDatabaseMissing('loans', [
            'organization_id' => $organization->id,
        ]);
    }

    public function test_manager_cannot_create_or_modify_admin_users(): void
    {
        $organization = $this->makeOrganization();
        $manager = $this->makeUser($organization, 'manager');
        $admin = $this->makeUser($organization, 'admin');

        Sanctum::actingAs($manager);
        $this->postJson('/api/v1/users', [
            'name' => 'Escalated Admin',
            'email' => 'escalated@example.com',
            'password' => 'password123',
            'role' => 'admin',
        ])->assertForbidden();

        $this->assertDatabaseMissing('users', [
            'email' => 'escalated@example.com',
        ]);

        $this->putJson("/api/v1/users/{$admin->id}", [
            'name' => 'Changed By Manager',
        ])->assertForbidden();

        $this->assertSame('Test User', $admin->fresh()->name);
    }

    public function test_user_branch_must_belong_to_the_same_organization(): void
    {
        $organization = $this->makeOrganization('Own Lending');
        $otherOrganization = $this->makeOrganization('Other Lending');
        $manager = $this->makeUser($organization, 'manager');
        $otherBranch = Branch::withoutGlobalScopes()->create([
            'organization_id' => $otherOrganization->id,
            'name' => 'Other Branch',
            'is_main' => true,
        ]);

        Sanctum::actingAs($manager);
        $response = $this->postJson('/api/v1/users', [
            'name' => 'Branch User',
            'email' => 'branch@example.com',
            'password' => 'password123',
            'role' => 'collector',
            'branch_id' => $otherBranch->id,
        ]);

        $response->assertUnprocessable();
        $this->assertDatabaseMissing('users', [
            'email' => 'branch@example.com',
        ]);
    }

    public function test_borrower_branch_must_belong_to_the_same_organization(): void
    {
        $organization = $this->makeOrganization('Own Lending');
        $otherOrganization = $this->makeOrganization('Other Lending');
        $manager = $this->makeUser($organization, 'manager');
        $otherBranch = Branch::withoutGlobalScopes()->create([
            'organization_id' => $otherOrganization->id,
            'name' => 'Other Branch',
            'is_main' => true,
        ]);

        Sanctum::actingAs($manager);
        $response = $this->postJson('/api/v1/borrowers', [
            'first_name' => 'Branch',
            'last_name' => 'Borrower',
            'phone' => '09170000000',
            'branch_id' => $otherBranch->id,
        ]);

        $response->assertUnprocessable();
        $this->assertDatabaseMissing('borrowers', [
            'first_name' => 'Branch',
            'last_name' => 'Borrower',
        ]);
    }

    public function test_branch_restricted_users_only_access_operational_records_in_their_branch(): void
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

        $borrowerA = $this->makeBorrower($organization);
        $borrowerA->update(['branch_id' => $branchA->id, 'reference_no' => 'BRW-A']);
        $borrowerB = $this->makeBorrower($organization);
        $borrowerB->update(['branch_id' => $branchB->id, 'reference_no' => 'BRW-B']);
        $loanA = $this->makeLoan($organization, $borrowerA, [
            'branch_id' => $branchA->id,
            'loan_no' => 'LN-A',
        ]);
        $loanB = $this->makeLoan($organization, $borrowerB, [
            'branch_id' => $branchB->id,
            'loan_no' => 'LN-B',
        ]);
        $product = LoanProduct::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Test Product',
            'interest_rate' => 0,
            'interest_type' => 'flat',
            'term_months' => 1,
            'min_amount' => 0,
            'max_amount' => 0,
            'penalty_rate' => 0,
            'is_active' => true,
        ]);

        $paymentA = Payment::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'loan_id' => $loanA->id,
            'borrower_id' => $borrowerA->id,
            'branch_id' => $branchA->id,
            'receipt_no' => 'RCPT-A',
            'amount' => 100,
            'method' => 'cash',
            'status' => 'posted',
            'paid_at' => now(),
        ]);
        $paymentB = Payment::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'loan_id' => $loanB->id,
            'borrower_id' => $borrowerB->id,
            'branch_id' => $branchB->id,
            'receipt_no' => 'RCPT-B',
            'amount' => 200,
            'method' => 'cash',
            'status' => 'posted',
            'paid_at' => now(),
        ]);

        Sanctum::actingAs($manager);

        $borrowers = $this->getJson('/api/v1/borrowers')->assertOk();
        $this->assertSame(['BRW-A'], collect($borrowers->json('data'))->pluck('reference_no')->all());
        $this->getJson("/api/v1/borrowers/{$borrowerB->id}")->assertNotFound();

        $loans = $this->getJson('/api/v1/loans')->assertOk();
        $this->assertSame(['LN-A'], collect($loans->json('data'))->pluck('loan_no')->all());
        $this->getJson("/api/v1/loans/{$loanB->id}")->assertNotFound();

        $payments = $this->getJson('/api/v1/payments')->assertOk();
        $this->assertSame(['RCPT-A'], collect($payments->json('data'))->pluck('receipt_no')->all());
        $this->getJson("/api/v1/payments/{$paymentB->id}")->assertNotFound();

        $this->postJson('/api/v1/payments', [
            'loan_id' => $loanB->id,
            'amount' => 50,
            'method' => 'cash',
        ])->assertNotFound();

        $this->postJson('/api/v1/loans', [
            'borrower_id' => $borrowerB->id,
            'loan_product_id' => $product->id,
            'principal' => 1000,
            'term_months' => 1,
        ])->assertNotFound();
    }

    public function test_collector_can_use_operational_dashboard_without_financial_report_data(): void
    {
        $organization = $this->makeOrganization();
        $collector = $this->makeUser($organization, 'collector');

        Sanctum::actingAs($collector);
        $response = $this->getJson('/api/v1/analytics/dashboard')->assertOk();
        $keys = collect($response->json('data.kpis'))->pluck('key');
        $chartKeys = collect($response->json('data.charts'))->pluck('key');

        $this->assertTrue($keys->contains('expected_collections'));
        $this->assertFalse($keys->contains('total_capital'));
        $this->assertFalse($keys->contains('net_profit'));
        $this->assertFalse($chartKeys->contains('income_vs_expenses'));

        $this->getJson('/api/v1/analytics/charts/income_vs_expenses')->assertForbidden();
        $this->getJson('/api/v1/reports/financial')->assertForbidden();
    }

    public function test_route_bound_records_from_other_organizations_are_not_found(): void
    {
        $organization = $this->makeOrganization('Own Lending');
        $otherOrganization = $this->makeOrganization('Other Lending');
        $user = $this->makeUser($organization);
        $otherLoan = $this->makeLoan(
            $otherOrganization,
            $this->makeBorrower($otherOrganization),
        );

        Sanctum::actingAs($user);
        $this->getJson("/api/v1/loans/{$otherLoan->id}")->assertNotFound();
    }

    public function test_branch_restricted_manager_cannot_access_central_financial_resources(): void
    {
        $organization = $this->makeOrganization();
        $branch = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'North Branch',
            'is_main' => false,
        ]);
        $manager = $this->makeUser($organization, 'manager');
        $manager->update(['branch_id' => $branch->id]);

        Sanctum::actingAs($manager);
        $this->getJson('/api/v1/investors')->assertForbidden();
        $this->getJson('/api/v1/reports/investors')->assertForbidden();
        $this->getJson('/api/v1/accounting/accounts')->assertForbidden();
        $this->getJson('/api/v1/analytics/charts/branch_performance')->assertForbidden();
        $this->postJson('/api/v1/branches', ['name' => 'Unauthorized Branch'])->assertForbidden();
        $this->putJson('/api/v1/settings/organization', ['name' => 'Unauthorized Name'])->assertForbidden();
        $this->getJson('/api/v1/settings/config/penalties')->assertForbidden();
        $this->getJson('/api/v1/settings/subscription')->assertForbidden();

        $dashboard = $this->getJson('/api/v1/analytics/dashboard')->assertOk();
        $keys = collect($dashboard->json('data.kpis'))->pluck('key');
        $this->assertFalse($keys->contains('total_capital'));
        $this->assertFalse($keys->contains('available_cash'));
        $this->assertTrue($keys->contains('net_profit'));
    }

    public function test_settings_configuration_is_strictly_validated(): void
    {
        $organization = $this->makeOrganization();
        $manager = $this->makeUser($organization, 'manager');

        Sanctum::actingAs($manager);
        $this->putJson('/api/v1/settings/config/unknown', [
            'anything' => 'value',
        ])->assertNotFound();

        $validPenaltySettings = [
            'daily_rate' => 0.1,
            'grace_days' => 3,
            'cap_percent' => 25,
            'basis' => 'balance',
        ];
        $this->putJson('/api/v1/settings/config/penalty', [
            ...$validPenaltySettings,
            'injected' => true,
        ])->assertUnprocessable();
        $this->putJson('/api/v1/settings/config/penalty', [
            ...$validPenaltySettings,
            'basis' => 'unsupported',
        ])->assertUnprocessable();

        $this->putJson('/api/v1/settings/config/penalty', $validPenaltySettings)
            ->assertOk();

        $stored = DB::table('settings')
            ->where('organization_id', $organization->id)
            ->where('section', 'penalty')
            ->value('values');
        $this->assertSame('balance', json_decode((string) $stored, true)['basis'] ?? null);
    }

    public function test_login_is_throttled_per_account_after_repeated_failures(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $user->update(['email' => 'throttle-target@example.com']);

        for ($attempt = 0; $attempt < 5; $attempt++) {
            $this->postJson('/api/v1/auth/login', [
                'email' => 'throttle-target@example.com',
                'password' => 'wrong-password',
            ])->assertUnprocessable();
        }

        $response = $this->postJson('/api/v1/auth/login', [
            'email' => 'throttle-target@example.com',
            'password' => 'wrong-password',
        ])->assertUnprocessable();

        $this->assertStringContainsString(
            'Too many login attempts',
            (string) $response->json('message'),
        );
    }
}
