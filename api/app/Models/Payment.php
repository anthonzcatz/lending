<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Payment extends Model
{
    use BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'branch_id', 'loan_id', 'borrower_id',
        'receipt_no', 'amount', 'principal_paid', 'interest_paid',
        'penalty_paid', 'excess_amount', 'remaining_balance', 'method', 'status', 'paid_at',
        'schedule_allocations', 'collected_by', 'notes', 'reversal_reason',
        'reversed_at',
    ];

    protected $appends = ['borrower_name', 'loan_no', 'collected_by_name'];

    protected function casts(): array
    {
        return [
            'paid_at' => 'datetime',
            'reversed_at' => 'datetime',
            'amount' => 'float',
            'principal_paid' => 'float',
            'interest_paid' => 'float',
            'penalty_paid' => 'float',
            'excess_amount' => 'float',
            'remaining_balance' => 'float',
            'schedule_allocations' => 'array',
        ];
    }

    public function loan(): BelongsTo
    {
        return $this->belongsTo(Loan::class);
    }

    public function borrower(): BelongsTo
    {
        return $this->belongsTo(Borrower::class);
    }

    public function collector(): BelongsTo
    {
        return $this->belongsTo(User::class, 'collected_by');
    }

    public function getBorrowerNameAttribute(): string
    {
        $b = $this->borrower;

        return $b ? trim("{$b->first_name} {$b->last_name}") : '';
    }

    public function getLoanNoAttribute(): string
    {
        return $this->loan?->loan_no ?? '';
    }

    public function getCollectedByNameAttribute(): string
    {
        return $this->collector?->name ?? '';
    }
}
