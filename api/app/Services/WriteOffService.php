<?php

namespace App\Services;

use App\Models\ActivityLog;
use App\Models\Loan;
use Illuminate\Support\Facades\DB;

/**
 * Write-off workflow for uncollectible loans. Writing off does not
 * forgive the debt — it moves the outstanding principal out of the
 * receivable books into bad debt expense, flags the borrower as
 * blacklisted, and keeps the loan open to recovery payments.
 */
class WriteOffService
{
    public function writeOff(Loan $loan, string $reason, int $byUserId): Loan
    {
        abort_unless(in_array($loan->status, ['active', 'overdue']), 422, 'Only active or overdue loans can be written off.');
        abort_if((float) $loan->outstanding_principal <= 0
            && (float) $loan->outstanding_interest <= 0
            && (float) $loan->outstanding_penalty <= 0, 422, 'Loan has no outstanding balance to write off.');

        $loan = DB::transaction(function () use ($loan, $reason, $byUserId) {
            $loan = Loan::query()
                ->lockForUpdate()
                ->findOrFail($loan->id);
            abort_unless(in_array($loan->status, ['active', 'overdue']), 422, 'Only active or overdue loans can be written off.');
            abort_if((float) $loan->outstanding_principal <= 0
                && (float) $loan->outstanding_interest <= 0
                && (float) $loan->outstanding_penalty <= 0, 422, 'Loan has no outstanding balance to write off.');

            app(AccountingPoster::class)->postWriteOff($loan, $byUserId);

            $loan->update([
                'status' => 'written_off',
                'written_off_at' => now(),
                'write_off_reason' => $reason,
                'written_off_by' => $byUserId,
            ]);

            // A write-off blacklists the borrower: no new loans until
            // a manager manually clears the risk level.
            $loan->borrower?->update(['risk_level' => 'blacklisted']);

            ActivityLog::record('loan.written_off', 'loan', $loan->id, [
                'reason' => $reason,
                'outstanding_principal' => $loan->outstanding_principal,
            ], $loan->organization_id);

            return $loan->fresh(['borrower']);
        });

        app(OpsNotifier::class)->notifyOrg(
            $loan->organization_id,
            'loan_written_off',
            'Loan written off',
            sprintf(
                'Loan %s (%s) was written off. Outstanding principal ₱%s moved to bad debt. Reason: %s',
                $loan->loan_no,
                $loan->borrower
                    ? trim("{$loan->borrower->first_name} {$loan->borrower->last_name}")
                    : 'borrower',
                number_format((float) $loan->outstanding_principal, 2),
                $reason,
            ),
            loanId: $loan->id,
            branchId: $loan->branch_id === null ? null : (int) $loan->branch_id,
            permission: 'loans.view',
        );

        return $loan;
    }
}
