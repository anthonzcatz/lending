<?php

namespace Tests\Feature;

use App\Models\Branch;
use App\Services\LoanService;
use App\Services\OpsNotifier;
use App\Services\PaymentService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class OpsNotificationTest extends TestCase
{
    use RefreshDatabase;

    public function test_notifications_fan_out_to_org_users_and_dedupe_by_type_and_date(): void
    {
        $organization = $this->makeOrganization();
        $firstUser = $this->makeUser($organization);
        $secondUser = $this->makeUser($organization);
        $otherOrganization = $this->makeOrganization('Other Lending');
        $otherUser = $this->makeUser($otherOrganization);

        app(OpsNotifier::class)->notifyOrg(
            (int) $organization->id,
            'due_reminder',
            'Collections due today',
            'One installment is due.',
            loanId: 3,
            paymentId: 4,
            extra: ['date' => '2026-12-17'],
        );

        $this->assertDatabaseCount('notifications', 2);
        $this->assertDatabaseHas('notifications', [
            'notifiable_id' => $firstUser->id,
            'notifiable_type' => $firstUser::class,
        ]);
        $this->assertDatabaseHas('notifications', [
            'notifiable_id' => $secondUser->id,
            'notifiable_type' => $secondUser::class,
        ]);
        $this->assertDatabaseMissing('notifications', [
            'notifiable_id' => $otherUser->id,
        ]);
        $notification = DB::table('notifications')
            ->where('notifiable_id', $firstUser->id)
            ->firstOrFail();
        $payload = json_decode($notification->data, true, flags: JSON_THROW_ON_ERROR);

        $this->assertSame('due_reminder', $payload['type']);
        Sanctum::actingAs($firstUser);
        $this->getJson('/api/v1/notifications')
            ->assertOk()
            ->assertJsonPath('data.0.loan_id', 3)
            ->assertJsonPath('data.0.payment_id', 4)
            ->assertJsonPath('data.0.date', '2026-12-17');
        $this->assertTrue(app(OpsNotifier::class)->alreadySentToday(
            'due_reminder',
            (int) $organization->id,
            '2026-12-17',
        ));
        $this->assertFalse(app(OpsNotifier::class)->alreadySentToday(
            'due_reminder',
            (int) $organization->id,
            '2026-12-18',
        ));

        DB::table('notifications')
            ->where('notifiable_id', $firstUser->id)
            ->update(['read_at' => now()]);
        $this->assertTrue(app(OpsNotifier::class)->alreadySentToday(
            'due_reminder',
            (int) $organization->id,
            '2026-12-17',
        ));
    }

    public function test_operational_notifications_skip_disabled_users(): void
    {
        $organization = $this->makeOrganization();
        $activeUser = $this->makeUser($organization);
        $disabledUser = $this->makeUser($organization);
        $disabledUser->update(['disabled_at' => now()]);

        app(OpsNotifier::class)->notifyOrg(
            (int) $organization->id,
            'payment_posted',
            'Payment posted',
            'A payment was posted.',
        );

        $this->assertDatabaseHas('notifications', [
            'notifiable_id' => $activeUser->id,
        ]);
        $this->assertDatabaseMissing('notifications', [
            'notifiable_id' => $disabledUser->id,
        ]);
    }

    public function test_payment_post_and_reversal_keep_the_allocation_waterfall_and_notify(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $this->actingAs($user);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower, [
            'principal' => 990,
            'interest_amount' => 5,
            'total_payable' => 1000,
            'outstanding_principal' => 990,
            'outstanding_interest' => 5,
            'outstanding_penalty' => 5,
        ]);
        $this->makeSchedule($loan, [
            'amount_due' => 995,
            'principal_due' => 990,
            'interest_due' => 5,
        ]);

        $payment = app(PaymentService::class)->post(
            $loan,
            ['amount' => 1000, 'paid_at' => '2026-12-17 12:00:00'],
            (int) $user->id,
        );

        $this->assertSame(5.0, (float) $payment->penalty_paid);
        $this->assertSame(5.0, (float) $payment->interest_paid);
        $this->assertSame(990.0, (float) $payment->principal_paid);
        $this->assertSame(0.0, (float) $payment->remaining_balance);
        $this->assertSame('settled', $payment->loan->status);

        $this->assertNotificationTypes($user->id, [
            'payment_posted',
            'loan_settled',
        ]);

        app(PaymentService::class)->reverse(
            $payment,
            'Duplicate collection entry',
            (int) $user->id,
        );
        $this->assertSame(
            'pending',
            $loan->fresh()->schedules()->firstOrFail()->status,
        );
        $this->assertNotificationTypes($user->id, [
            'payment_posted',
            'loan_settled',
            'payment_reversed',
        ]);
    }

    public function test_penalty_payment_does_not_reduce_installments_or_reverse_as_scheduled_principal(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $this->actingAs($user);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower, [
            'principal' => 1000,
            'interest_amount' => 200,
            'total_payable' => 1200,
            'outstanding_principal' => 1000,
            'outstanding_interest' => 200,
            'outstanding_penalty' => 50,
        ]);
        $schedule = $this->makeSchedule($loan, [
            'amount_due' => 1200,
            'principal_due' => 1000,
            'interest_due' => 200,
        ]);

        $payment = app(PaymentService::class)->post(
            $loan,
            ['amount' => 125, 'paid_at' => '2026-12-17 12:00:00'],
            (int) $user->id,
        );

        $this->assertSame(50.0, (float) $payment->penalty_paid);
        $this->assertSame(75.0, (float) $payment->interest_paid);
        $this->assertSame(0.0, (float) $payment->principal_paid);
        $this->assertSame(75.0, (float) $schedule->fresh()->amount_paid);
        $this->assertSame('partial', $schedule->fresh()->status);
        $this->assertSame(1125.0, (float) $payment->remaining_balance);

        app(PaymentService::class)->reverse(
            $payment,
            'Test reversal',
            (int) $user->id,
        );

        $this->assertSame(0.0, (float) $schedule->fresh()->amount_paid);
        $this->assertSame('pending', $schedule->fresh()->status);
        $this->assertSame(50.0, (float) $loan->fresh()->outstanding_penalty);
        $this->assertSame(200.0, (float) $loan->fresh()->outstanding_interest);
    }

    public function test_approval_and_direct_settlement_generate_lifecycle_notifications(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $this->actingAs($user);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower, [
            'status' => 'pending',
            'loan_product_id' => null,
            'term_months' => 1,
        ]);

        $approved = app(LoanService::class)->approve($loan, (int) $user->id);
        $this->assertSame('active', $approved->status);

        app(LoanService::class)->settle($approved, 1100, 'cash', (int) $user->id);
        $this->assertNotificationTypes($user->id, [
            'loan_approved',
            'payment_posted',
            'loan_settled',
        ]);
    }

    public function test_restructuring_preserves_accrued_penalties(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $this->actingAs($user);
        $borrower = $this->makeBorrower($organization);
        $loan = $this->makeLoan($organization, $borrower, [
            'status' => 'overdue',
            'principal' => 1000,
            'outstanding_principal' => 800,
            'outstanding_interest' => 100,
            'outstanding_penalty' => 20,
        ]);
        $openSchedule = $this->makeSchedule($loan);
        $paidSchedule = $this->makeSchedule($loan, [
            'installment_no' => 2,
            'amount_due' => 100,
            'principal_due' => 90,
            'interest_due' => 10,
            'amount_paid' => 100,
            'status' => 'paid',
        ]);

        $restructured = app(LoanService::class)->restructure(
            $loan,
            2,
            24,
            'Extend repayment term',
        );

        $this->assertSame(20.0, (float) $restructured->outstanding_penalty);
        $this->assertCount(4, $restructured->schedules);
        $closed = $restructured->schedules->firstWhere('id', $openSchedule->id);
        $this->assertSame('restructured', $closed->status);
        $this->assertSame(1100.0, (float) $closed->original_amount_due);
        $this->assertSame(0.0, (float) $closed->amount_due);
        $preservedPaid = $restructured->schedules->firstWhere('id', $paidSchedule->id);
        $this->assertSame('paid', $preservedPaid->status);
        $this->assertSame(100.0, (float) $preservedPaid->amount_paid);
        $newInstallments = $restructured->schedules
            ->where('status', 'pending')
            ->pluck('installment_no')
            ->sort()
            ->values()
            ->all();
        $this->assertSame([3, 4], $newInstallments);
    }

    public function test_due_digest_sends_one_org_wide_digest_to_central_users_and_branch_scoped_digest_to_collectors(): void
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
        $collectorA = $this->makeUser($organization, 'collector');
        $collectorA->update(['branch_id' => $branchA->id]);
        $collectorB = $this->makeUser($organization, 'collector');
        $collectorB->update(['branch_id' => $branchB->id]);

        $borrower = $this->makeBorrower($organization);
        $loanA = $this->makeLoan($organization, $borrower, [
            'branch_id' => $branchA->id,
        ]);
        $this->makeSchedule($loanA, [
            'due_date' => '2026-12-17',
            'amount_due' => 100,
        ]);
        $loanB = $this->makeLoan($organization, $borrower, [
            'branch_id' => $branchB->id,
        ]);
        $this->makeSchedule($loanB, [
            'due_date' => '2026-12-17',
            'amount_due' => 200,
        ]);

        $this->artisan('notifications:due-digest', ['--date' => '2026-12-17'])
            ->assertSuccessful();

        $payloadsFor = fn (int $userId) => DB::table('notifications')
            ->where('notifiable_id', $userId)
            ->pluck('data')
            ->map(fn (string $data): array => json_decode(
                $data,
                true,
                flags: JSON_THROW_ON_ERROR,
            ))
            ->where('type', 'due_reminder')
            ->values();

        $adminDigests = $payloadsFor((int) $admin->id);
        $this->assertCount(1, $adminDigests);
        $this->assertSame('org', $adminDigests[0]['digest_scope']);
        $this->assertStringContainsString('₱300.00', $adminDigests[0]['body']);

        $branchADigests = $payloadsFor((int) $collectorA->id);
        $this->assertCount(1, $branchADigests);
        $this->assertSame("branch:{$branchA->id}", $branchADigests[0]['digest_scope']);
        $this->assertStringContainsString('₱100.00', $branchADigests[0]['body']);
        $this->assertStringNotContainsString('₱200.00', $branchADigests[0]['body']);
    }

    public function test_due_digest_summarizes_due_amounts_and_only_early_overdue_loans_once(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);

        $dueLoan = $this->makeLoan($organization, $borrower);
        $this->makeSchedule($dueLoan, [
            'due_date' => '2026-12-17',
            'amount_due' => 150,
            'amount_paid' => 50,
        ]);

        $earlyOverdueLoan = $this->makeLoan($organization, $borrower, [
            'status' => 'overdue',
            'outstanding_principal' => 500,
            'outstanding_interest' => 60,
            'outstanding_penalty' => 5,
        ]);
        $this->makeSchedule($earlyOverdueLoan, [
            'due_date' => '2026-12-14',
            'amount_due' => 500,
        ]);

        $olderOverdueLoan = $this->makeLoan($organization, $borrower, [
            'status' => 'overdue',
            'outstanding_principal' => 800,
        ]);
        $this->makeSchedule($olderOverdueLoan, [
            'due_date' => '2026-12-13',
            'amount_due' => 800,
        ]);

        $this->artisan('notifications:due-digest', ['--date' => '2026-12-17'])
            ->expectsOutput('Processed 1 organizations; sent 1 due and 1 overdue digests.')
            ->assertSuccessful();

        $payloads = DB::table('notifications')
            ->where('notifiable_id', $user->id)
            ->pluck('data')
            ->map(fn (string $data): array => json_decode(
                $data,
                true,
                flags: JSON_THROW_ON_ERROR,
            ));
        $due = $payloads->firstWhere('type', 'due_reminder');
        $overdue = $payloads->firstWhere('type', 'overdue_alert');

        $this->assertStringContainsString('1 installment is due today totaling ₱100.00', $due['body']);
        $this->assertStringContainsString('1 loan overdue by up to 3 days', $overdue['body']);
        $this->assertStringContainsString('₱565.00', $overdue['body']);

        $this->artisan('notifications:due-digest', ['--date' => '2026-12-17'])
            ->expectsOutput('Processed 1 organizations; sent 0 due and 0 overdue digests.')
            ->assertSuccessful();
        $this->assertSame(2, DB::table('notifications')
            ->where('notifiable_id', $user->id)
            ->count());
    }

    /**
     * @param  list<string>  $expectedTypes
     */
    private function assertNotificationTypes(int $userId, array $expectedTypes): void
    {
        $types = DB::table('notifications')
            ->where('notifiable_id', $userId)
            ->pluck('data')
            ->map(fn (string $data): string => json_decode(
                $data,
                true,
                flags: JSON_THROW_ON_ERROR,
            )['type'])
            ->all();

        $this->assertEqualsCanonicalizing($expectedTypes, $types);
    }
}
