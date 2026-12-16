<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class PenaltyAccrual extends Model
{
    use BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'loan_id', 'loan_schedule_id', 'accrual_date',
        'basis_amount', 'rate', 'amount',
    ];

    protected function casts(): array
    {
        return [
            'accrual_date' => 'date',
            'basis_amount' => 'float',
            'rate' => 'float',
            'amount' => 'float',
        ];
    }

    public function loan(): BelongsTo
    {
        return $this->belongsTo(Loan::class);
    }
}
