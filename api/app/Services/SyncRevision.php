<?php

namespace App\Services;

use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;

/**
 * Monotonic per-organization data revision used by the mobile app's
 * near-real-time polling. Bumps requested inside a transaction are
 * coalesced and applied after commit, so rolled-back financial operations
 * never publish a revision and the counter row is not held locked while
 * the business transaction does its work.
 */
class SyncRevision
{
    /** @var array<int, true> */
    private static array $pending = [];

    public static function bump(?int $organizationId): void
    {
        if ($organizationId === null || $organizationId <= 0) {
            return;
        }

        if (DB::transactionLevel() === 0) {
            static::bumpNow($organizationId);

            return;
        }

        if (isset(static::$pending[$organizationId])) {
            return;
        }
        static::$pending[$organizationId] = true;

        DB::afterCommit(function () use ($organizationId): void {
            unset(static::$pending[$organizationId]);
            static::bumpNow($organizationId);
        });
        DB::afterRollBack(function () use ($organizationId): void {
            unset(static::$pending[$organizationId]);
        });
    }

    private static function bumpNow(int $organizationId): void
    {
        if (
            DB::table('organization_sync_revisions')
                ->where('organization_id', $organizationId)
                ->increment('revision') > 0
        ) {
            return;
        }

        try {
            DB::table('organization_sync_revisions')->insert([
                'organization_id' => $organizationId,
                'revision' => 1,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        } catch (QueryException $exception) {
            if (($exception->errorInfo[0] ?? null) !== '23000') {
                throw $exception;
            }
            DB::table('organization_sync_revisions')
                ->where('organization_id', $organizationId)
                ->increment('revision');
        }
    }
}
