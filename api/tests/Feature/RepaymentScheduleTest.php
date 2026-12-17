<?php

namespace Tests\Feature;

use App\Models\Loan;
use App\Models\LoanProduct;
use App\Services\LoanService;
use App\Services\RepaymentScheduleService;
use Carbon\Carbon;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Validation\ValidationException;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class RepaymentScheduleTest extends TestCase
{
    use RefreshDatabase;

    public function test_weekly_schedule_uses_the_selected_weekday_and_preserves_totals(): void
    {
        $loan = $this->scheduleLoan([
            'term_months' => 1,
            'repayment_frequency' => 'weekly',
            'first_payment_date' => '2026-12-19',
        ]);

        $plan = app(RepaymentScheduleService::class)->build(
            $loan,
            Carbon::parse('2026-12-15'),
        );

        $dates = array_column($plan['installments'], 'due_date');
        $this->assertSame([
            '2026-12-19',
            '2026-12-26',
            '2027-01-02',
            '2027-01-09',
        ], $dates);
        $this->assertSame('Saturday', Carbon::parse($dates[0])->format('l'));
        $this->assertSame('2027-01-09', $plan['maturity_date']);
        $this->assertEquals(
            1000,
            array_sum(array_column($plan['installments'], 'principal_due')),
        );
        $this->assertEquals(
            100,
            array_sum(array_column($plan['installments'], 'interest_due')),
        );
        $this->assertEquals(
            1100,
            array_sum(array_column($plan['installments'], 'amount_due')),
        );
    }

    public function test_weekly_schedule_can_start_on_the_following_payday(): void
    {
        $loan = $this->scheduleLoan([
            'term_months' => 1,
            'repayment_frequency' => 'weekly',
            'first_payment_date' => '2026-12-26',
        ]);

        $plan = app(RepaymentScheduleService::class)->build(
            $loan,
            Carbon::parse('2026-12-15'),
        );

        $this->assertSame([
            '2026-12-26',
            '2027-01-02',
            '2027-01-09',
        ], array_column($plan['installments'], 'due_date'));
    }

    public function test_diminishing_interest_is_time_weighted_but_keeps_the_quoted_total(): void
    {
        $loan = $this->scheduleLoan([
            'term_months' => 1,
            'interest_type' => 'diminishing',
            'repayment_frequency' => 'weekly',
            'first_payment_date' => '2026-12-19',
        ]);

        $plan = app(RepaymentScheduleService::class)->build(
            $loan,
            Carbon::parse('2026-12-15'),
        );
        $interestAmounts = array_column($plan['installments'], 'interest_due');

        $this->assertEquals(100, array_sum($interestAmounts));
        $this->assertNotSame($interestAmounts[0], $interestAmounts[1]);
        $this->assertEquals(
            1100,
            array_sum(array_column($plan['installments'], 'amount_due')),
        );
    }

    public function test_every_fifteen_days_uses_a_fixed_day_interval(): void
    {
        $loan = $this->scheduleLoan([
            'term_months' => 2,
            'repayment_frequency' => 'every_15_days',
            'first_payment_date' => '2027-01-01',
        ]);

        $plan = app(RepaymentScheduleService::class)->build(
            $loan,
            Carbon::parse('2026-12-17'),
        );

        $this->assertSame([
            '2027-01-01',
            '2027-01-16',
            '2027-01-31',
            '2027-02-15',
        ], array_column($plan['installments'], 'due_date'));
    }

    public function test_monthly_schedule_repeats_on_the_fifteenth(): void
    {
        $loan = $this->scheduleLoan([
            'term_months' => 3,
            'repayment_frequency' => 'monthly',
            'repayment_day_of_month' => 15,
            'first_payment_date' => '2027-01-15',
        ]);

        $plan = app(RepaymentScheduleService::class)->build(
            $loan,
            Carbon::parse('2026-12-17'),
        );

        $this->assertSame([
            '2027-01-15',
            '2027-02-15',
            '2027-03-15',
        ], array_column($plan['installments'], 'due_date'));
    }

    public function test_monthly_first_payment_can_be_set_separately_from_the_payday(): void
    {
        $loan = $this->scheduleLoan([
            'term_months' => 3,
            'repayment_frequency' => 'monthly',
            'repayment_day_of_month' => 15,
            'first_payment_date' => '2027-01-30',
        ]);

        $plan = app(RepaymentScheduleService::class)->build(
            $loan,
            Carbon::parse('2026-12-17'),
        );

        $this->assertSame([
            '2027-01-30',
            '2027-02-15',
            '2027-03-15',
        ], array_column($plan['installments'], 'due_date'));
    }

    public function test_monthly_day_thirty_recovers_after_a_short_month(): void
    {
        $loan = $this->scheduleLoan([
            'term_months' => 2,
            'repayment_frequency' => 'monthly',
            'repayment_day_of_month' => 30,
            'first_payment_date' => '2027-02-28',
        ]);

        $plan = app(RepaymentScheduleService::class)->build(
            $loan,
            Carbon::parse('2027-01-30'),
        );

        $this->assertSame([
            '2027-02-28',
            '2027-03-30',
        ], array_column($plan['installments'], 'due_date'));
    }

    public function test_monthly_day_thirty_one_clamps_each_short_month_without_drifting(): void
    {
        $loan = $this->scheduleLoan([
            'term_months' => 3,
            'repayment_frequency' => 'monthly',
            'repayment_day_of_month' => 31,
            'first_payment_date' => '2027-02-28',
        ]);

        $plan = app(RepaymentScheduleService::class)->build(
            $loan,
            Carbon::parse('2027-01-31'),
        );

        $this->assertSame([
            '2027-02-28',
            '2027-03-31',
            '2027-04-30',
        ], array_column($plan['installments'], 'due_date'));
    }

    public function test_approval_records_actual_release_date_and_uses_first_payment_date(): void
    {
        $this->travelTo(Carbon::parse('2026-12-17 09:00:00'));
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        Sanctum::actingAs($user);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower, [
            'status' => 'pending',
            'term_months' => 1,
            'repayment_frequency' => 'weekly',
            'first_payment_date' => '2026-12-19',
        ]);

        $this->postJson("/api/v1/loans/{$loan->id}/approve", [
            'disbursed_at' => '2026-12-15',
            'first_payment_date' => '2026-12-19',
        ])->assertOk();
        $approved = $loan->fresh(['schedules']);

        $this->assertSame('2026-12-15', $approved->disbursed_at->toDateString());
        $this->assertSame(
            '2026-12-19',
            $approved->first_payment_date->toDateString(),
        );
        $this->assertSame('2027-01-09', $approved->maturity_date->toDateString());
        $this->assertCount(4, $approved->schedules);
        $this->assertDatabaseHas('journal_entries', [
            'source_type' => Loan::class,
            'source_id' => $loan->id,
            'date' => '2026-12-15 00:00:00',
        ]);
    }

    public function test_late_approval_keeps_the_saved_weekday_cadence(): void
    {
        $this->travelTo(Carbon::parse('2026-12-17 09:00:00'));
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        Sanctum::actingAs($user);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower, [
            'status' => 'pending',
            'term_months' => 1,
            'repayment_frequency' => 'weekly',
            'first_payment_date' => '2026-12-12',
        ]);

        $this->postJson("/api/v1/loans/{$loan->id}/approve", [
            'disbursed_at' => '2026-12-15',
        ])->assertOk();

        $approved = $loan->fresh(['schedules']);
        $this->assertSame(
            '2026-12-19',
            $approved->first_payment_date->toDateString(),
        );
        $this->assertSame('Saturday', $approved->first_payment_date->format('l'));
    }

    public function test_restructure_preserves_the_actual_release_date(): void
    {
        $this->travelTo(Carbon::parse('2026-12-17 09:00:00'));
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        Sanctum::actingAs($user);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower, [
            'status' => 'active',
            'disbursed_at' => '2026-06-17',
            'repayment_frequency' => 'weekly',
            'repayment_day_of_month' => null,
            'first_payment_date' => '2026-06-20',
        ]);

        $restructured = app(LoanService::class)->restructure(
            $loan,
            2,
            12,
            'Keep weekly salary schedule',
        );

        $this->assertSame('2026-06-17', $restructured->disbursed_at->toDateString());
        $this->assertSame(
            '2026-12-19',
            $restructured->first_payment_date->toDateString(),
        );
    }

    public function test_loan_application_persists_the_monthly_payday_configuration(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        Sanctum::actingAs($user);
        $borrower = $this->makeBorrower($organization);
        $product = LoanProduct::create([
            'organization_id' => $organization->id,
            'name' => 'Salary loan',
            'interest_rate' => 12,
            'interest_type' => 'flat',
            'term_months' => 12,
            'min_amount' => 1000,
            'max_amount' => 100000,
            'penalty_rate' => 0.1,
            'is_active' => true,
        ]);

        $this->postJson('/api/v1/loans', [
            'borrower_id' => $borrower->id,
            'loan_product_id' => $product->id,
            'principal' => 12000,
            'term_months' => 12,
            'planned_disbursement_date' => '2026-12-17',
            'repayment_frequency' => 'monthly',
            'repayment_day_of_month' => 15,
            'first_payment_date' => '2027-01-15',
        ])->assertCreated();

        $loan = Loan::query()
            ->where('borrower_id', $borrower->id)
            ->firstOrFail();
        $this->assertSame(
            '2026-12-17',
            $loan->planned_disbursement_date->toDateString(),
        );
        $this->assertSame('monthly', $loan->repayment_frequency);
        $this->assertSame(15, $loan->repayment_day_of_month);
        $this->assertSame('2027-01-15', $loan->first_payment_date->toDateString());
        $this->assertNull($loan->disbursed_at);
    }

    public function test_loan_application_rejects_an_unsupported_frequency(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        Sanctum::actingAs($user);
        $borrower = $this->makeBorrower($organization);
        $product = LoanProduct::create([
            'organization_id' => $organization->id,
            'name' => 'Salary loan',
            'interest_rate' => 12,
            'interest_type' => 'flat',
            'term_months' => 12,
            'min_amount' => 1000,
            'max_amount' => 100000,
            'penalty_rate' => 0.1,
            'is_active' => true,
        ]);

        $this->postJson('/api/v1/loans', [
            'borrower_id' => $borrower->id,
            'loan_product_id' => $product->id,
            'principal' => 12000,
            'term_months' => 12,
            'repayment_frequency' => 'biweekly',
        ])->assertUnprocessable()
            ->assertJsonValidationErrors('repayment_frequency');
    }

    public function test_non_monthly_first_payment_must_be_after_release(): void
    {
        $this->expectException(ValidationException::class);

        app(RepaymentScheduleService::class)->resolveFirstPaymentDate(
            Carbon::parse('2026-12-15'),
            'weekly',
            null,
            Carbon::parse('2026-12-15'),
        );
    }

    /**
     * @param  array<string, mixed>  $attributes
     */
    private function scheduleLoan(array $attributes = []): Loan
    {
        return new Loan(array_merge([
            'principal' => 1000,
            'interest_amount' => 100,
            'interest_type' => 'flat',
            'term_months' => 1,
            'repayment_frequency' => 'monthly',
        ], $attributes));
    }
}
