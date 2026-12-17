<?php

namespace Tests\Feature;

use App\Services\PaymentService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Validation\ValidationException;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class SelectedSchedulePaymentTest extends TestCase
{
    use RefreshDatabase;

    public function test_payment_can_target_later_installments_and_reverse_the_same_rows(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $this->actingAs($user);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower, [
            'principal' => 300,
            'interest_amount' => 30,
            'total_payable' => 335,
            'outstanding_principal' => 300,
            'outstanding_interest' => 30,
            'outstanding_penalty' => 5,
        ]);

        $march = $this->makeSchedule($loan, [
            'installment_no' => 1,
            'due_date' => '2027-03-15',
            'amount_due' => 110,
            'principal_due' => 100,
            'interest_due' => 10,
        ]);
        $april = $this->makeSchedule($loan, [
            'installment_no' => 2,
            'due_date' => '2027-04-15',
            'amount_due' => 110,
            'principal_due' => 100,
            'interest_due' => 10,
        ]);
        $may = $this->makeSchedule($loan, [
            'installment_no' => 3,
            'due_date' => '2027-05-15',
            'amount_due' => 110,
            'principal_due' => 100,
            'interest_due' => 10,
        ]);

        $payment = app(PaymentService::class)->post(
            $loan,
            [
                'amount' => 155,
                'paid_at' => '2026-12-17 12:00:00',
                'schedule_allocations' => [
                    ['schedule_id' => $april->id, 'amount' => 40],
                    ['schedule_id' => $may->id, 'amount' => 110],
                ],
            ],
            (int) $user->id,
        );

        $this->assertSame(5.0, (float) $payment->penalty_paid);
        $this->assertSame(30.0, (float) $payment->interest_paid);
        $this->assertSame(120.0, (float) $payment->principal_paid);
        $this->assertSame(0.0, (float) $march->fresh()->amount_paid);
        $this->assertSame(40.0, (float) $april->fresh()->amount_paid);
        $this->assertSame('partial', $april->fresh()->status);
        $this->assertSame(110.0, (float) $may->fresh()->amount_paid);
        $this->assertSame('paid', $may->fresh()->status);
        $this->assertEquals([
            ['schedule_id' => $april->id, 'amount' => 40.0],
            ['schedule_id' => $may->id, 'amount' => 110.0],
        ], $payment->schedule_allocations);

        app(PaymentService::class)->reverse(
            $payment,
            'Selected-installment reversal test',
            (int) $user->id,
        );

        $this->assertSame(0.0, (float) $march->fresh()->amount_paid);
        $this->assertSame(0.0, (float) $april->fresh()->amount_paid);
        $this->assertSame('pending', $april->fresh()->status);
        $this->assertSame(0.0, (float) $may->fresh()->amount_paid);
        $this->assertSame('pending', $may->fresh()->status);
    }

    public function test_payments_endpoint_accepts_selected_later_installments(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower, [
            'principal' => 300,
            'interest_amount' => 30,
            'total_payable' => 330,
            'outstanding_principal' => 300,
            'outstanding_interest' => 30,
            'outstanding_penalty' => 0,
        ]);

        $march = $this->makeSchedule($loan, [
            'installment_no' => 1,
            'due_date' => '2027-03-15',
            'amount_due' => 110,
            'principal_due' => 100,
            'interest_due' => 10,
        ]);
        $april = $this->makeSchedule($loan, [
            'installment_no' => 2,
            'due_date' => '2027-04-15',
            'amount_due' => 110,
            'principal_due' => 100,
            'interest_due' => 10,
        ]);
        $may = $this->makeSchedule($loan, [
            'installment_no' => 3,
            'due_date' => '2027-05-15',
            'amount_due' => 110,
            'principal_due' => 100,
            'interest_due' => 10,
        ]);

        Sanctum::actingAs($user);
        $this->postJson('/api/v1/payments', [
            'loan_id' => $loan->id,
            'amount' => 110,
            'method' => 'cash',
            'schedule_allocations' => [
                ['schedule_id' => $april->id, 'amount' => 110],
            ],
        ])
            ->assertCreated()
            ->assertJsonPath('data.schedule_allocations.0.schedule_id', $april->id);

        $this->assertSame(0.0, (float) $march->fresh()->amount_paid);
        $this->assertSame(110.0, (float) $april->fresh()->amount_paid);
        $this->assertSame('paid', $april->fresh()->status);
        $this->assertSame(0.0, (float) $may->fresh()->amount_paid);
    }

    public function test_selected_schedule_must_belong_to_the_loan_being_paid(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $this->actingAs($user);

        $firstBorrower = $this->makeBorrower($organization);
        $firstLoan = $this->makeLoan($organization, $firstBorrower);
        $secondBorrower = $this->makeBorrower($organization);
        $secondLoan = $this->makeLoan($organization, $secondBorrower);
        $foreignSchedule = $this->makeSchedule($secondLoan, [
            'amount_due' => 1100,
            'principal_due' => 1000,
            'interest_due' => 100,
        ]);

        $this->expectException(ValidationException::class);

        app(PaymentService::class)->post(
            $firstLoan,
            [
                'amount' => 100,
                'schedule_allocations' => [
                    ['schedule_id' => $foreignSchedule->id, 'amount' => 100],
                ],
            ],
            (int) $user->id,
        );
    }
}
