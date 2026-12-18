<?php

namespace Tests\Feature;

use App\Models\Branch;
use App\Models\LoanProduct;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class LoanProductManagementTest extends TestCase
{
    use RefreshDatabase;

    public function test_manager_can_create_and_update_a_loan_product(): void
    {
        $organization = $this->makeOrganization();
        $manager = $this->makeUser($organization, 'manager');

        Sanctum::actingAs($manager);
        $created = $this->postJson('/api/v1/loan-products', [
            'name' => 'Weekly Salary Loan',
            'description' => 'For employees paid every Saturday.',
            'interest_rate' => 12,
            'interest_type' => 'diminishing',
            'term_months' => 6,
            'min_amount' => 1000,
            'max_amount' => 20000,
            'penalty_rate' => 0.1,
            'is_active' => true,
        ])->assertCreated();

        $productId = (int) $created->json('data.id');
        $this->assertDatabaseHas('loan_products', [
            'id' => $productId,
            'organization_id' => $organization->id,
            'name' => 'Weekly Salary Loan',
            'interest_type' => 'diminishing',
            'is_active' => true,
        ]);

        $this->putJson("/api/v1/loan-products/{$productId}", [
            'interest_rate' => 10,
            'is_active' => false,
        ])->assertOk();

        $product = LoanProduct::withoutGlobalScopes()->findOrFail($productId);
        $this->assertSame(10.0, (float) $product->interest_rate);
        $this->assertFalse((bool) $product->is_active);
    }

    public function test_branch_restricted_manager_cannot_change_organization_wide_products(): void
    {
        $organization = $this->makeOrganization();
        $branch = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch A',
            'is_main' => true,
        ]);
        $manager = $this->makeUser($organization, 'manager');
        $manager->update(['branch_id' => $branch->id]);

        Sanctum::actingAs($manager);
        $this->postJson('/api/v1/loan-products', [
            'name' => 'Branch Forbidden Product',
            'interest_rate' => 12,
            'interest_type' => 'flat',
            'term_months' => 6,
            'min_amount' => 1000,
            'max_amount' => 20000,
            'penalty_rate' => 0.1,
        ])->assertForbidden();
    }

    public function test_product_validation_rejects_invalid_amount_ranges(): void
    {
        $organization = $this->makeOrganization();
        $manager = $this->makeUser($organization, 'manager');

        Sanctum::actingAs($manager);
        $this->postJson('/api/v1/loan-products', [
            'name' => 'Invalid Product',
            'interest_rate' => 12,
            'interest_type' => 'flat',
            'term_months' => 6,
            'min_amount' => 20000,
            'max_amount' => 1000,
            'penalty_rate' => 0.1,
        ])->assertUnprocessable();

        $this->assertDatabaseMissing('loan_products', [
            'organization_id' => $organization->id,
            'name' => 'Invalid Product',
        ]);
    }

    public function test_staff_cannot_manage_loan_products(): void
    {
        $organization = $this->makeOrganization();
        $staff = $this->makeUser($organization, 'staff');

        Sanctum::actingAs($staff);
        $this->postJson('/api/v1/loan-products', [
            'name' => 'Forbidden Product',
            'interest_rate' => 12,
            'interest_type' => 'flat',
            'term_months' => 6,
            'min_amount' => 1000,
            'max_amount' => 20000,
            'penalty_rate' => 0.1,
        ])->assertForbidden();
    }

    public function test_product_update_does_not_rewrite_existing_loan_terms(): void
    {
        $organization = $this->makeOrganization();
        $manager = $this->makeUser($organization, 'manager');
        $borrower = $this->makeBorrower($organization);
        $product = LoanProduct::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Original Product',
            'interest_rate' => 12,
            'interest_type' => 'flat',
            'term_months' => 6,
            'min_amount' => 1000,
            'max_amount' => 20000,
            'penalty_rate' => 0.1,
            'is_active' => true,
        ]);
        $loan = $this->makeLoan($organization, $borrower, [
            'loan_product_id' => $product->id,
            'interest_rate' => 12,
        ]);

        Sanctum::actingAs($manager);
        $this->putJson("/api/v1/loan-products/{$product->id}", [
            'interest_rate' => 20,
        ])->assertOk();

        $this->assertSame(12.0, (float) $loan->fresh()->interest_rate);
    }
}
