<?php

namespace App\Models;

use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;

#[Fillable([
    'organization_id', 'branch_id', 'name', 'email',
    'password', 'role', 'permissions', 'disabled_at', 'must_change_password',
])]
#[Hidden(['password', 'remember_token'])]
class User extends Authenticatable
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory, Notifiable;

    public function organization(): BelongsTo
    {
        return $this->belongsTo(Organization::class);
    }

    public function branch(): BelongsTo
    {
        return $this->belongsTo(Branch::class);
    }

    /**
     * Permissions granted to the user's role. Admin gets '*'.
     * Custom grants in the permissions JSON column extend these.
     */
    /**
     * Canonical permission map per role — single source of truth for
     * both resolution and the roles directory endpoint.
     */
    public static function rolePermissions(): array
    {
        return [
            'admin' => ['*'],
            'manager' => [
                'loans.view', 'loans.create', 'loans.approve', 'loans.settle', 'loans.restructure', 'loans.writeoff', 'audit.view',
                'borrowers.view', 'borrowers.create', 'borrowers.edit',
                'payments.view', 'payments.record', 'payments.reverse',
                'investors.view', 'investors.manage', 'accounting.view',
                'accounting.manage', 'reports.view', 'settings.manage',
                'users.manage', 'expenses.manage',
            ],
            'collector' => [
                'loans.view', 'borrowers.view', 'payments.view',
                'payments.record', 'collections.view', 'collections.manage',
            ],
            'staff' => [
                'loans.view', 'borrowers.view', 'payments.view',
            ],
        ];
    }

    public function resolvedPermissions(): array
    {
        $custom = $this->permissions ?? [];
        if ($this->role === 'admin') {
            return ['*'];
        }
        $roleMap = static::rolePermissions();

        return array_values(array_unique(array_merge(
            $roleMap[$this->role] ?? $roleMap['staff'],
            $custom,
        )));
    }

    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'must_change_password' => 'boolean',
            'permissions' => 'array',
        ];
    }
}
