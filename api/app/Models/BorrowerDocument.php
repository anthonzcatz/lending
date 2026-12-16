<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class BorrowerDocument extends Model
{
    protected $fillable = ['borrower_id', 'name', 'type', 'path', 'size_bytes'];

    public function borrower(): BelongsTo
    {
        return $this->belongsTo(Borrower::class);
    }
}
