<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class LoanSchedule extends Model
{
    protected $fillable = [
        'loan_id', 'installment_no', 'due_date', 'amount_due',
        'principal_due', 'interest_due', 'amount_paid', 'status',
        'original_amount_due', 'original_principal_due', 'original_interest_due',
        'restructured_at',
    ];

    protected function casts(): array
    {
        return [
            'due_date' => 'date',
            'amount_due' => 'float',
            'principal_due' => 'float',
            'interest_due' => 'float',
            'amount_paid' => 'float',
            'original_amount_due' => 'float',
            'original_principal_due' => 'float',
            'original_interest_due' => 'float',
            'restructured_at' => 'datetime',
        ];
    }

    public function loan(): BelongsTo
    {
        return $this->belongsTo(Loan::class);
    }
}
