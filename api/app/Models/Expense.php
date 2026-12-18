<?php

namespace App\Models;

use App\Models\Concerns\BelongsToBranch;
use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Expense extends Model
{
    use BelongsToBranch, BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'branch_id', 'category', 'amount', 'date',
        'description', 'vendor', 'status', 'recorded_by',
    ];

    protected $appends = ['recorded_by_name'];

    protected function casts(): array
    {
        return ['date' => 'date', 'amount' => 'float'];
    }

    public function recorder(): BelongsTo
    {
        return $this->belongsTo(User::class, 'recorded_by');
    }

    public function getRecordedByNameAttribute(): string
    {
        return $this->recorder?->name ?? '';
    }
}
