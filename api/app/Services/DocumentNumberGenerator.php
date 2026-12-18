<?php

namespace App\Services;

use App\Models\Borrower;
use App\Models\JournalEntry;
use App\Models\Loan;
use App\Models\Payment;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;

/**
 * Transaction-safe per-organization document numbers.
 *
 * The caller must already be inside a database transaction. Counter rows are
 * locked before incrementing so simultaneous users cannot receive the same
 * borrower, loan, receipt, or journal number.
 */
class DocumentNumberGenerator
{
    public function borrowerReference(int $organizationId): string
    {
        return sprintf(
            'BRW-%05d',
            $this->next($organizationId, 'borrower', $this->initialValue('borrower', $organizationId)),
        );
    }

    public function loanNumber(int $organizationId): string
    {
        return sprintf(
            'LN-%s-%05d',
            now()->format('y'),
            $this->next($organizationId, 'loan', $this->initialValue('loan', $organizationId)),
        );
    }

    public function receiptNumber(int $organizationId): string
    {
        $year = now()->format('Y');

        return sprintf(
            'RCPT-%s-%06d',
            $year,
            $this->next(
                $organizationId,
                "receipt:{$year}",
                $this->initialValue('receipt', $organizationId, (int) $year),
            ),
        );
    }

    public function journalEntryNumber(int $organizationId): string
    {
        return sprintf(
            'JE-%06d',
            $this->next($organizationId, 'journal_entry', $this->initialValue('journal_entry', $organizationId)),
        );
    }

    private function next(int $organizationId, string $key, int $initialValue): int
    {
        $row = $this->counterRow($organizationId, $key);

        if ($row === null) {
            try {
                DB::table('document_counters')->insert([
                    'organization_id' => $organizationId,
                    'key' => $key,
                    'value' => $initialValue,
                    'created_at' => now(),
                    'updated_at' => now(),
                ]);
            } catch (QueryException $exception) {
                if (($exception->errorInfo[0] ?? null) !== '23000') {
                    throw $exception;
                }
                // Another request initialized the counter first; lock that row below.
            }
            $row = $this->counterRow($organizationId, $key);
        }

        if ($row === null) {
            throw new \RuntimeException('Unable to initialize the document number counter.');
        }

        $next = ((int) $row->value) + 1;
        DB::table('document_counters')
            ->where('id', $row->id)
            ->update(['value' => $next, 'updated_at' => now()]);

        return $next;
    }

    private function counterRow(int $organizationId, string $key): ?object
    {
        return DB::table('document_counters')
            ->where('organization_id', $organizationId)
            ->where('key', $key)
            ->lockForUpdate()
            ->first();
    }

    private function initialValue(string $type, int $organizationId, ?int $year = null): int
    {
        $query = match ($type) {
            'borrower' => Borrower::withoutGlobalScopes()
                ->where('organization_id', $organizationId),
            'loan' => Loan::withoutGlobalScopes()
                ->where('organization_id', $organizationId),
            'receipt' => Payment::withoutGlobalScopes()
                ->where('organization_id', $organizationId)
                ->when($year, fn ($query) => $query->whereYear('created_at', $year)),
            'journal_entry' => JournalEntry::withoutGlobalScopes()
                ->where('organization_id', $organizationId),
            default => null,
        };
        if ($query === null) {
            return 0;
        }

        $column = match ($type) {
            'borrower' => 'reference_no',
            'loan' => 'loan_no',
            'receipt' => 'receipt_no',
            default => 'entry_no',
        };

        return $query->pluck($column)
            ->map(fn ($number) => preg_match('/(\d+)$/', (string) $number, $matches) === 1
                ? (int) $matches[1]
                : 0)
            ->max() ?? 0;
    }
}
