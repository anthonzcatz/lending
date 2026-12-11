<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;

class Account extends Model
{
    use BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'code', 'name', 'type', 'balance', 'is_active',
    ];

    protected $casts = ['is_active' => 'boolean', 'balance' => 'float'];
}
