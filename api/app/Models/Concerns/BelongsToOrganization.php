<?php

namespace App\Models\Concerns;

use Illuminate\Database\Eloquent\Builder;

/**
 * Tenant isolation: every query is scoped to the authenticated user's
 * organization and organization_id is auto-populated on create (§A4).
 */
trait BelongsToOrganization
{
    public static function bootBelongsToOrganization(): void
    {
        static::addGlobalScope('organization', function (Builder $query) {
            if ($orgId = auth()->user()?->organization_id) {
                $query->where(
                    $query->getModel()->getTable() . '.organization_id',
                    $orgId,
                );
            }
        });

        static::creating(function ($model) {
            if (empty($model->organization_id)) {
                $model->organization_id = auth()->user()?->organization_id;
            }
        });
    }
}
