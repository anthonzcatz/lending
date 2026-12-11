<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;

class Branch extends Model
{
    use BelongsToOrganization;

    protected $fillable = ['organization_id', 'name', 'is_main'];

    protected $casts = ['is_main' => 'boolean'];
}
