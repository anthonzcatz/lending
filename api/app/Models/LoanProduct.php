<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;

class LoanProduct extends Model
{
    use BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'name', 'description', 'interest_rate',
        'interest_type', 'term_months', 'min_amount', 'max_amount',
        'penalty_rate', 'is_active',
    ];

    protected $casts = [
        'interest_rate' => 'float',
        'penalty_rate' => 'float',
        'min_amount' => 'float',
        'max_amount' => 'float',
        'is_active' => 'boolean',
    ];
}
