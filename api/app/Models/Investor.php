<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Investor extends Model
{
    use BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'name', 'email', 'phone', 'status',
        'total_capital', 'share_percent', 'profit_earned',
    ];

    public function capitalTransactions(): HasMany
    {
        return $this->hasMany(CapitalTransaction::class);
    }

    public function distributions(): HasMany
    {
        return $this->hasMany(ProfitDistribution::class);
    }
}
