<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class PromiseToPay extends Model
{
    use BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'loan_id', 'borrower_id', 'promised_date',
        'amount', 'note', 'status', 'created_by', 'resolved_at',
    ];

    protected $appends = ['borrower_name', 'loan_no'];

    protected function casts(): array
    {
        return [
            'promised_date' => 'date',
            'amount' => 'float',
            'resolved_at' => 'datetime',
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

    public function creator(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by');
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
}
