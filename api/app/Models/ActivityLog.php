<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;

class ActivityLog extends Model
{
    use BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'user_id', 'action',
        'subject_type', 'subject_id', 'meta',
    ];

    protected $casts = ['meta' => 'array'];

    public static function record(string $action, ?string $type = null, ?int $id = null, array $meta = [], ?int $orgId = null): void
    {
        static::create([
            'organization_id' => $orgId,
            'user_id' => auth()->id(),
            'action' => $action,
            'subject_type' => $type,
            'subject_id' => $id,
            'meta' => $meta,
        ]);
    }
}
