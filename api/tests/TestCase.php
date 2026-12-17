<?php

namespace Tests;

use App\Models\Borrower;
use App\Models\Loan;
use App\Models\LoanSchedule;
use App\Models\Organization;
use App\Models\User;
use Illuminate\Foundation\Testing\TestCase as BaseTestCase;
use Illuminate\Support\Str;

abstract class TestCase extends BaseTestCase
{
    protected function makeOrganization(string $name = 'Test Lending'): Organization
    {
        return Organization::create([
            'name' => $name,
            'currency' => 'PHP',
            'timezone' => 'Asia/Manila',
        ]);
    }

    protected function makeBorrower(Organization $organization): Borrower
    {
        return Borrower::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'reference_no' => 'BRW-'.Str::upper(Str::random(8)),
            'first_name' => 'Test',
            'last_name' => 'Borrower',
            'phone' => '09170000000',
        ]);
    }

    /**
     * @param  array<string, mixed>  $attributes
     */
    protected function makeLoan(
        Organization $organization,
        Borrower $borrower,
        array $attributes = [],
    ): Loan {
        return Loan::withoutGlobalScopes()->create(array_merge([
            'organization_id' => $organization->id,
            'borrower_id' => $borrower->id,
            'loan_product_id' => null,
            'loan_no' => 'LN-'.Str::upper(Str::random(10)),
            'principal' => 1000,
            'interest_rate' => 0,
            'interest_type' => 'flat',
            'penalty_rate' => 0.1,
            'interest_amount' => 100,
            'total_payable' => 1100,
            'outstanding_principal' => 1000,
            'outstanding_interest' => 100,
            'outstanding_penalty' => 0,
            'term_months' => 1,
            'status' => 'active',
        ], $attributes));
    }

    /**
     * @param  array<string, mixed>  $attributes
     */
    protected function makeSchedule(Loan $loan, array $attributes = []): LoanSchedule
    {
        return LoanSchedule::create(array_merge([
            'loan_id' => $loan->id,
            'installment_no' => 1,
            'due_date' => '2026-12-01',
            'amount_due' => 1100,
            'principal_due' => 1000,
            'interest_due' => 100,
            'amount_paid' => 0,
            'status' => 'pending',
        ], $attributes));
    }

    protected function makeUser(
        Organization $organization,
        string $role = 'admin',
    ): User {
        return User::factory()->create([
            'organization_id' => $organization->id,
            'name' => 'Test User',
            'role' => $role,
        ]);
    }
}
