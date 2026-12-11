<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class CapitalTransaction extends Model
{
    use BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'investor_id', 'type', 'amount',
        'status', 'transacted_at', 'recorded_by', 'notes',
    ];

    protected $appends = ['investor_name'];

    protected function casts(): array
    {
        return ['transacted_at' => 'datetime', 'amount' => 'float'];
    }

    public function investor(): BelongsTo
    {
        return $this->belongsTo(Investor::class);
    }

    public function getInvestorNameAttribute(): string
    {
        return $this->investor?->name ?? '';
    }
}
