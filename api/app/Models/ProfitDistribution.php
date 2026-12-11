<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class ProfitDistribution extends Model
{
    use BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'investor_id', 'period', 'amount',
        'share_percent', 'status', 'distributed_at',
    ];

    protected $appends = ['investor_name'];

    protected function casts(): array
    {
        return [
            'distributed_at' => 'datetime',
            'amount' => 'float',
            'share_percent' => 'float',
        ];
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
