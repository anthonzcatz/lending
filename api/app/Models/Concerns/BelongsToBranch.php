<?php

namespace App\Models\Concerns;

use Illuminate\Database\Eloquent\Builder;

/**
 * Branch isolation for operational records. Organization admins and users
 * without a branch assignment can see across the organization; a non-admin
 * assigned to a branch is limited to records in that branch.
 */
trait BelongsToBranch
{
    public static function bootBelongsToBranch(): void
    {
        static::addGlobalScope('branch', function (Builder $query) {
            $branchId = auth()->user()?->branchRestriction();
            if ($branchId !== null) {
                $query->where(
                    $query->getModel()->getTable().'.branch_id',
                    $branchId,
                );
            }
        });
    }
}
