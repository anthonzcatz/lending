<?php

namespace App\Models;

use App\Models\Concerns\BelongsToBranch;
use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Loan extends Model
{
    use BelongsToBranch, BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'branch_id', 'borrower_id', 'loan_product_id',
        'loan_no', 'principal', 'interest_rate', 'interest_type', 'penalty_rate',
        'interest_amount', 'total_payable', 'outstanding_principal',
        'outstanding_interest', 'outstanding_penalty', 'term_months',
        'status', 'disbursed_at', 'planned_disbursement_date',
        'repayment_frequency', 'repayment_day_of_month', 'first_payment_date',
        'maturity_date', 'approved_by', 'notes',
        'written_off_at', 'write_off_reason', 'written_off_by',
        'comaker_name', 'comaker_phone', 'comaker_relation',
        'collateral_type', 'collateral_description', 'collateral_value',
    ];

    protected $appends = ['borrower_name', 'product_name', 'next_due_date', 'next_due_amount', 'branch_name'];

    protected function casts(): array
    {
        return [
            'disbursed_at' => 'date',
            'planned_disbursement_date' => 'date',
            'repayment_day_of_month' => 'integer',
            'first_payment_date' => 'date',
            'maturity_date' => 'date',
            'principal' => 'float',
            'interest_rate' => 'float',
            'penalty_rate' => 'float',
            'interest_amount' => 'float',
            'total_payable' => 'float',
            'outstanding_principal' => 'float',
            'outstanding_interest' => 'float',
            'outstanding_penalty' => 'float',
            'written_off_at' => 'datetime',
            'collateral_value' => 'float',
        ];
    }

    public function borrower(): BelongsTo
    {
        return $this->belongsTo(Borrower::class);
    }

    public function product(): BelongsTo
    {
        return $this->belongsTo(LoanProduct::class, 'loan_product_id');
    }

    public function branch(): BelongsTo
    {
        return $this->belongsTo(Branch::class);
    }

    public function schedules(): HasMany
    {
        return $this->hasMany(LoanSchedule::class);
    }

    public function payments(): HasMany
    {
        return $this->hasMany(Payment::class);
    }

    public function promises(): HasMany
    {
        return $this->hasMany(PromiseToPay::class);
    }

    public function getBorrowerNameAttribute(): string
    {
        $b = $this->borrower;

        return $b ? trim("{$b->first_name} {$b->last_name}") : '';
    }

    public function getProductNameAttribute(): string
    {
        return $this->product?->name ?? '';
    }

    public function getBranchNameAttribute(): ?string
    {
        return $this->branch?->name;
    }

    public function getNextDueDateAttribute(): ?string
    {
        $next = $this->nextDueSchedule();

        return $next?->due_date?->toDateString();
    }

    public function getNextDueAmountAttribute(): float
    {
        $next = $this->nextDueSchedule();

        return $next ? round((float) $next->amount_due - (float) $next->amount_paid, 2) : 0.0;
    }

    private ?LoanSchedule $nextDueSchedule = null;

    private bool $nextDueLoaded = false;

    private function nextDueSchedule(): ?LoanSchedule
    {
        if (! $this->nextDueLoaded) {
            $this->nextDueLoaded = true;
            $this->nextDueSchedule = $this->relationLoaded('schedules')
                ? $this->schedules
                    ->filter(fn ($s) => (float) $s->amount_paid < (float) $s->amount_due)
                    ->sortBy('due_date')
                    ->first()
                : $this->schedules()
                    ->whereColumn('amount_paid', '<', 'amount_due')
                    ->orderBy('due_date')
                    ->first();
        }

        return $this->nextDueSchedule;
    }
}
