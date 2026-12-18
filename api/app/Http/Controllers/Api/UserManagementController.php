<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\Rule;
use Illuminate\Validation\Rules\Password;
use Illuminate\Validation\ValidationException;

class UserManagementController extends Controller
{
    public function store(Request $request)
    {
        $this->authorize($request);

        $data = $request->validate([
            'name' => ['required', 'string', 'max:120'],
            'email' => ['required', 'email', 'max:160', 'unique:users,email'],
            'password' => ['required', 'string', Password::min(8)->letters()->numbers()],
            'role' => ['required', 'in:admin,manager,collector,staff'],
            'branch_id' => [
                'nullable',
                Rule::exists('branches', 'id')->where(
                    fn ($query) => $query->where(
                        'organization_id',
                        $request->user()->organization_id,
                    ),
                ),
            ],
        ]);

        $branchRestriction = $request->user()->branchRestriction();
        if ($branchRestriction !== null) {
            if (
                array_key_exists('branch_id', $data)
                && $data['branch_id'] !== null
                && (int) $data['branch_id'] !== $branchRestriction
            ) {
                throw ValidationException::withMessages([
                    'branch_id' => ['You can only create users for your assigned branch.'],
                ]);
            }
            $data['branch_id'] = $branchRestriction;
        }

        $this->abortIfAdminManagementNotAllowed($request, null, $data['role']);

        $user = User::create([
            'organization_id' => $request->user()->organization_id,
            'name' => $data['name'],
            'email' => $data['email'],
            'password' => Hash::make($data['password']),
            'role' => $data['role'],
            'branch_id' => $data['branch_id'] ?? null,
            'must_change_password' => true,
        ]);

        ActivityLog::record('user.created', 'user', $user->id, [
            'name' => $user->name,
            'email' => $user->email,
            'role' => $user->role,
        ]);

        return response()->json(['data' => $this->payload($user)], 201);
    }

    public function update(Request $request, User $user)
    {
        $this->authorize($request);
        $this->abortOtherTenant($request, $user);
        $this->abortOutsideBranchRestriction($request, $user);

        $data = $request->validate([
            'name' => ['sometimes', 'string', 'max:120'],
            'email' => ['sometimes', 'email', 'max:160', Rule::unique('users', 'email')->ignore($user->id)],
            'role' => ['sometimes', 'in:admin,manager,collector,staff'],
            'branch_id' => [
                'nullable',
                Rule::exists('branches', 'id')->where(
                    fn ($query) => $query->where(
                        'organization_id',
                        $request->user()->organization_id,
                    ),
                ),
            ],
        ]);

        $branchRestriction = $request->user()->branchRestriction();
        if (
            $branchRestriction !== null
            && array_key_exists('branch_id', $data)
            && (int) ($data['branch_id'] ?? 0) !== $branchRestriction
        ) {
            throw ValidationException::withMessages([
                'branch_id' => ['You can only assign users to your assigned branch.'],
            ]);
        }

        $this->abortIfAdminManagementNotAllowed(
            $request,
            $user,
            $data['role'] ?? null,
        );

        if (($data['role'] ?? $user->role) !== 'admin' && $user->role === 'admin') {
            $this->abortIfLastAdmin($request, $user, 'demote');
        }

        $before = $user->getAttributes();
        $user->update($data);

        ActivityLog::record('user.updated', 'user', $user->id, [
            'changes' => ActivityLog::diff($user, $before) ?: null,
        ]);

        return ['data' => $this->payload($user->fresh())];
    }

    public function setDisabled(Request $request, User $user)
    {
        $this->authorize($request);
        $this->abortOtherTenant($request, $user);
        $this->abortOutsideBranchRestriction($request, $user);

        $this->abortIfAdminManagementNotAllowed($request, $user);

        $data = $request->validate(['disabled' => ['required', 'boolean']]);
        $disable = (bool) $data['disabled'];

        if ($disable && $user->id === $request->user()->id) {
            throw ValidationException::withMessages([
                'disabled' => ['You cannot disable your own account.'],
            ]);
        }
        if ($disable && $user->role === 'admin') {
            $this->abortIfLastAdmin($request, $user, 'disable');
        }

        $user->update(['disabled_at' => $disable ? now() : null]);
        if ($disable) {
            // Kill every live session so access stops immediately.
            $user->tokens()->delete();
        }

        ActivityLog::record(
            $disable ? 'user.disabled' : 'user.enabled',
            'user',
            $user->id,
            ['name' => $user->name, 'email' => $user->email],
        );

        return ['data' => $this->payload($user->fresh())];
    }

    public function resetPassword(Request $request, User $user)
    {
        $this->authorize($request);
        $this->abortOtherTenant($request, $user);
        $this->abortOutsideBranchRestriction($request, $user);

        $this->abortIfAdminManagementNotAllowed($request, $user);

        $data = $request->validate([
            'password' => ['required', 'string', Password::min(8)->letters()->numbers()],
        ]);

        $user->update([
            'password' => $data['password'],
            'must_change_password' => true,
        ]);
        // Force re-login everywhere with the new password.
        $user->tokens()->delete();

        ActivityLog::record('user.password_reset', 'user', $user->id, [
            'name' => $user->name,
            'email' => $user->email,
        ]);

        return ['message' => 'Password reset. The user must sign in again.'];
    }

    private function authorize(Request $request): void
    {
        $permissions = $request->user()->resolvedPermissions();
        abort_unless(
            in_array('*', $permissions) || in_array('users.manage', $permissions),
            403,
        );
    }

    private function abortOtherTenant(Request $request, User $user): void
    {
        abort_unless(
            $user->organization_id === $request->user()->organization_id,
            404,
        );
    }

    private function abortOutsideBranchRestriction(Request $request, User $user): void
    {
        $branchRestriction = $request->user()->branchRestriction();
        abort_unless(
            $branchRestriction === null || (int) $user->branch_id === $branchRestriction,
            404,
        );
    }

    private function abortIfLastAdmin(Request $request, User $user, string $verb): void
    {
        $admins = User::where('organization_id', $request->user()->organization_id)
            ->where('role', 'admin')
            ->whereNull('disabled_at')
            ->count();
        if ($admins <= 1) {
            throw ValidationException::withMessages([
                'role' => ["Cannot {$verb} the only active admin of the organization."],
            ]);
        }
    }

    private function abortIfAdminManagementNotAllowed(
        Request $request,
        ?User $target = null,
        ?string $role = null,
    ): void {
        if ($request->user()->role === 'admin') {
            return;
        }

        abort_if(
            $target?->role === 'admin' || $role === 'admin',
            403,
            'Only an admin can create or modify admin users.',
        );
    }

    private function payload(User $u): array
    {
        return [
            'id' => $u->id,
            'name' => $u->name,
            'email' => $u->email,
            'role' => $u->role,
            'branch_id' => $u->branch_id,
            'disabled' => $u->disabled_at !== null,
            'permissions' => $u->resolvedPermissions(),
        ];
    }
}
