<?php

namespace Tests\Feature;

use App\Models\PenaltyAccrual;
use App\Services\PenaltyService;
use Carbon\Carbon;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class PenaltyAccrualTest extends TestCase
{
    use RefreshDatabase;

    public function test_command_accrues_once_and_respects_the_grace_boundary(): void
    {
        $organization = $this->makeOrganization();
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower, [
            'principal' => 10000,
            'outstanding_principal' => 10000,
        ]);
        $eligibleSchedule = $this->makeSchedule($loan, [
            'installment_no' => 1,
            'due_date' => '2026-12-13',
            'amount_due' => 1000,
            'amount_paid' => 250,
        ]);
        $boundarySchedule = $this->makeSchedule($loan, [
            'installment_no' => 2,
            'due_date' => '2026-12-14',
            'amount_due' => 500,
        ]);
        $this->savePenaltySettings($organization->id, [
            'daily_rate' => 0.1,
            'grace_days' => 3,
            'cap_percent' => 25,
            'basis' => 'installment',
        ]);

        $this->artisan('loans:accrue-penalties', ['--date' => '2026-12-17'])
            ->expectsOutput('Accrued 1 penalty entries across 1 loans (₱0.75).')
            ->assertSuccessful();

        $this->assertDatabaseHas('penalty_accruals', [
            'organization_id' => $organization->id,
            'loan_id' => $loan->id,
            'loan_schedule_id' => $eligibleSchedule->id,
            'accrual_date' => '2026-12-17',
            'basis_amount' => 750,
            'rate' => 0.1,
            'amount' => 0.75,
        ]);
        $this->assertDatabaseMissing('penalty_accruals', [
            'loan_schedule_id' => $boundarySchedule->id,
        ]);
        $this->assertSame(0.75, (float) $loan->fresh()->outstanding_penalty);

        $this->artisan('loans:accrue-penalties', ['--date' => '2026-12-17'])
            ->expectsOutput('Accrued 0 penalty entries across 0 loans (₱0.00).')
            ->assertSuccessful();
        $this->assertSame(1, PenaltyAccrual::withoutGlobalScopes()->count());
    }

    public function test_balance_basis_clamps_daily_accrual_to_the_principal_cap(): void
    {
        $organization = $this->makeOrganization();
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower, [
            'principal' => 1000,
            'outstanding_principal' => 500,
            'outstanding_interest' => 100,
            'outstanding_penalty' => 249.5,
        ]);
        $this->makeSchedule($loan, [
            'due_date' => '2026-12-16',
            'amount_due' => 1100,
        ]);
        $this->savePenaltySettings($organization->id, [
            'daily_rate' => 0.1,
            'grace_days' => 0,
            'cap_percent' => 25,
            'basis' => 'balance',
        ]);

        $service = app(PenaltyService::class);
        $firstRun = $service->accrueForLoan($loan, Carbon::parse('2026-12-17'));

        $this->assertSame(['accruals' => 1, 'amount' => 0.5], $firstRun);
        $this->assertDatabaseHas('penalty_accruals', [
            'loan_id' => $loan->id,
            'loan_schedule_id' => PenaltyService::LOAN_LEVEL,
            'basis_amount' => 600,
            'amount' => 0.5,
        ]);
        $this->assertSame(250.0, (float) $loan->fresh()->outstanding_penalty);

        $secondDay = $service->accrueForLoan($loan, Carbon::parse('2026-12-18'));
        $this->assertSame(['accruals' => 0, 'amount' => 0.0], $secondDay);
        $this->assertSame(1, PenaltyAccrual::withoutGlobalScopes()->count());
    }

    public function test_zero_cap_setting_means_penalties_are_uncapped(): void
    {
        $organization = $this->makeOrganization();
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower, [
            'principal' => 1000,
            'outstanding_principal' => 1000,
        ]);
        $this->makeSchedule($loan, [
            'due_date' => '2026-12-16',
            'amount_due' => 1000,
        ]);
        $this->savePenaltySettings($organization->id, [
            'daily_rate' => 0.1,
            'grace_days' => 0,
            'cap_percent' => 0,
            'basis' => 'installment',
        ]);

        $result = app(PenaltyService::class)->accrueForLoan(
            $loan,
            Carbon::parse('2026-12-17'),
        );

        $this->assertSame(['accruals' => 1, 'amount' => 1.0], $result);
        $this->assertSame(1.0, (float) $loan->fresh()->outstanding_penalty);
    }

    /**
     * @param  array<string, int|float|string>  $values
     */
    private function savePenaltySettings(int $organizationId, array $values): void
    {
        DB::table('settings')->insert([
            'organization_id' => $organizationId,
            'section' => 'penalty',
            'values' => json_encode($values, JSON_THROW_ON_ERROR),
            'created_at' => now(),
            'updated_at' => now(),
        ]);
    }
}
