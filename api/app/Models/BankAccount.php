<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;

class BankAccount extends Model
{
    use BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'bank_name', 'account_name',
        'account_no', 'balance', 'last_reconciled_at',
    ];

    protected function casts(): array
    {
        return ['last_reconciled_at' => 'datetime', 'balance' => 'float'];
    }
}
