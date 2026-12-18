<?php

namespace App\Models;

use App\Models\Concerns\BelongsToBranch;
use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Borrower extends Model
{
    use BelongsToBranch, BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'branch_id', 'reference_no', 'first_name',
        'middle_name', 'last_name', 'phone', 'email', 'address',
        'status', 'risk_level', 'notes',
    ];

    protected $appends = ['active_loans', 'total_outstanding'];

    public function loans(): HasMany
    {
        return $this->hasMany(Loan::class);
    }

    public function documents(): HasMany
    {
        return $this->hasMany(BorrowerDocument::class);
    }

    public function payments(): HasMany
    {
        return $this->hasMany(Payment::class);
    }

    public function getActiveLoansAttribute(): int
    {
        return (int) ($this->attributes['active_loans'] ?? $this->loans()->whereIn('status', ['active', 'overdue'])->count());
    }

    public function getTotalOutstandingAttribute(): float
    {
        if (isset($this->attributes['total_outstanding'])) {
            return (float) $this->attributes['total_outstanding'];
        }

        return (float) $this->loans()
            ->whereIn('status', ['active', 'overdue'])
            ->selectRaw('COALESCE(SUM(outstanding_principal + outstanding_interest + outstanding_penalty), 0) as total')
            ->value('total');
    }
}
