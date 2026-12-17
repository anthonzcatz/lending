<?php

namespace Tests\Feature;

use App\Models\BankAccount;
use App\Models\Branch;
use App\Models\Payment;
use Illuminate\Foundation\Testing\RefreshDatabase;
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
}
