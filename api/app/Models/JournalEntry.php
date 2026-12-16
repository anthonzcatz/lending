<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class JournalEntry extends Model
{
    use BelongsToOrganization;

    protected $fillable = [
        'organization_id', 'entry_no', 'date', 'description',
        'debit_account_id', 'credit_account_id', 'amount',
        'status', 'recorded_by', 'source_type', 'source_id',
    ];

    protected $appends = ['debit_account_name', 'credit_account_name'];

    protected function casts(): array
    {
        return ['date' => 'date', 'amount' => 'float'];
    }

    public function debitAccount(): BelongsTo
    {
        return $this->belongsTo(Account::class, 'debit_account_id');
    }

    public function creditAccount(): BelongsTo
    {
        return $this->belongsTo(Account::class, 'credit_account_id');
    }

    public function getDebitAccountNameAttribute(): string
    {
        $a = $this->debitAccount;
        return $a ? "{$a->code} {$a->name}" : '';
    }

    public function getCreditAccountNameAttribute(): string
    {
        $a = $this->creditAccount;
        return $a ? "{$a->code} {$a->name}" : '';
    }
}
