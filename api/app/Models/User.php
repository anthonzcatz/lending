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
                'collections.view', 'collections.manage',
                'investors.view', 'investors.manage', 'accounting.view',
                'accounting.manage', 'reports.view', 'settings.manage',
                'users.manage', 'expenses.view', 'expenses.manage', 'dashboard.view',
            ],
            'collector' => [
                'loans.view', 'borrowers.view', 'payments.view',
                'payments.record', 'collections.view', 'collections.manage', 'dashboard.view',
            ],
            'staff' => [
                'loans.view', 'borrowers.view', 'payments.view', 'collections.view', 'dashboard.view',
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

    public function isAdmin(): bool
    {
        return $this->role === 'admin';
    }

    public function hasPermission(string $permission): bool
    {
        $permissions = $this->resolvedPermissions();

        return in_array('*', $permissions, true)
            || in_array($permission, $permissions, true);
    }

    /**
     * @param  array<int, string>  $permissions
     */
    public function hasAnyPermission(array $permissions): bool
    {
        foreach ($permissions as $permission) {
            if ($this->hasPermission($permission)) {
                return true;
            }
        }

        return false;
    }

    /**
     * Non-admin users assigned to a branch are restricted to that branch.
     * Null means the user may access organization-wide data.
     */
    public function branchRestriction(): ?int
    {
        if ($this->isAdmin()) {
            return null;
        }

        return $this->branch_id === null ? null : (int) $this->branch_id;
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
