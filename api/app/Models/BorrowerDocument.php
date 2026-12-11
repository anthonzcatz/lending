<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class BorrowerDocument extends Model
{
    protected $fillable = ['borrower_id', 'name', 'type', 'path', 'size_bytes'];
}
