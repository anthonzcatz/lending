<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\Branch;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class SettingsController extends Controller
{
    public function organization(Request $request)
    {
        $org = $request->user()->organization;
        return ['data' => [
            'name' => $org->name,
            'currency' => $org->currency,
            'timezone' => $org->timezone,
            'logo_url' => $org->logo_path,
        ]];
    }

    public function branches()
    {
        return ['data' => Branch::orderByDesc('is_main')->orderBy('name')->get()];
    }

    public function storeBranch(Request $request)
    {
        $this->authorizeSettings($request);

        $data = $request->validate([
            'name' => ['required', 'string', 'max:120'],
            'is_main' => ['sometimes', 'boolean'],
        ]);

        $branch = DB::transaction(function () use ($request, $data) {
            if ($data['is_main'] ?? false) {
                Branch::where('organization_id', $request->user()->organization_id)
                    ->update(['is_main' => false]);
            }
            return Branch::create([
                'organization_id' => $request->user()->organization_id,
                'name' => $data['name'],
                'is_main' => $data['is_main'] ?? false,
            ]);
        });

        ActivityLog::record('branch.created', 'branch', $branch->id, [
            'name' => $branch->name,
            'is_main' => $branch->is_main,
        ]);

        return response()->json(['data' => $branch], 201);
    }

    public function updateBranch(Request $request, Branch $branch)
    {
        $this->authorizeSettings($request);
        abort_unless(
            $branch->organization_id === $request->user()->organization_id,
            404,
        );

        $data = $request->validate([
            'name' => ['sometimes', 'string', 'max:120'],
            'is_main' => ['sometimes', 'boolean'],
        ]);

        DB::transaction(function () use ($request, $branch, $data) {
            if ($data['is_main'] ?? false) {
                Branch::where('organization_id', $request->user()->organization_id)
                    ->where('id', '!=', $branch->id)
                    ->update(['is_main' => false]);
            }
            $branch->update($data);
        });

        ActivityLog::record('branch.updated', 'branch', $branch->id, [
            'name' => $branch->name,
            'is_main' => $branch->is_main,
        ]);

        return ['data' => $branch->fresh()];
    }

    public function updateOrganization(Request $request)
    {
        $this->authorizeSettings($request);

        $data = $request->validate([
            'name' => ['sometimes', 'string', 'max:160'],
            'timezone' => ['sometimes', 'string', 'max:64'],
        ]);

        $org = $request->user()->organization;
        $before = $org->only(['name', 'timezone']);
        $org->update($data);

        ActivityLog::record('organization.updated', 'organization', $org->id, [
            'before' => $before,
            'after' => $org->only(['name', 'timezone']),
        ]);

        return ['data' => [
            'name' => $org->name,
            'currency' => $org->currency,
            'timezone' => $org->timezone,
            'logo_url' => $org->logo_path,
        ]];
    }

    private function authorizeSettings(Request $request): void
    {
        $permissions = $request->user()->resolvedPermissions();
        abort_unless(
            in_array('*', $permissions) || in_array('settings.manage', $permissions),
            403,
        );
    }

    public function users(Request $request)
    {
        $permissions = $request->user()->resolvedPermissions();
        abort_unless(
            in_array('*', $permissions) || in_array('users.manage', $permissions),
            403,
        );

        $query = User::where('organization_id', $request->user()->organization_id);
        if ($search = $request->string('search')->trim()->toString()) {
            $query->where(function ($q) use ($search) {
                $q->where('name', 'like', "%{$search}%")
                    ->orWhere('email', 'like', "%{$search}%");
            });
        }
        return $query->orderBy('name')
            ->paginate((int) $request->integer('per_page', 20))
            ->through(fn (User $u) => [
                'id' => $u->id,
                'name' => $u->name,
                'email' => $u->email,
                'role' => $u->role,
                'branch_id' => $u->branch_id,
                'disabled' => $u->disabled_at !== null,
                'permissions' => $u->resolvedPermissions(),
            ]);
    }

    /**
     * Roles = the static permission map; custom grants live on users.
     */
    public function roles()
    {
        return ['data' => collect(User::rolePermissions())
            ->map(fn ($permissions, $name) => [
                'name' => $name,
                'permissions' => $permissions,
            ])
            ->values()];
    }

    public function configuration(Request $request, string $section)
    {
        $row = DB::table('settings')
            ->where('organization_id', $request->user()->organization_id)
            ->where('section', $section)
            ->first();
        return ['data' => $row ? (array) json_decode($row->values, true) : new \stdClass()];
    }

    public function saveConfiguration(Request $request, string $section)
    {
        abort_unless(
            in_array('*', $request->user()->resolvedPermissions())
                || in_array('settings.manage', $request->user()->resolvedPermissions()),
            403,
        );

        $values = $request->except(['_token']);
        DB::table('settings')->updateOrInsert(
            [
                'organization_id' => $request->user()->organization_id,
                'section' => $section,
            ],
            [
                'values' => json_encode($values),
                'updated_at' => now(),
                'created_at' => now(),
            ],
        );
        ActivityLog::record('settings.updated', 'settings', null, [
            'section' => $section,
            'values' => $values,
        ]);
        return ['message' => 'Configuration saved'];
    }

    public function subscription(Request $request)
    {
        $row = DB::table('settings')
            ->where('organization_id', $request->user()->organization_id)
            ->where('section', 'subscription')
            ->first();
        $values = $row ? (array) json_decode($row->values, true) : [];
        return ['data' => [
            'plan' => $values['plan'] ?? 'Starter',
            'status' => $values['status'] ?? 'active',
            'renews_at' => $values['renews_at'] ?? now()->addMonth()->toDateString(),
            'seats_used' => User::where('organization_id', $request->user()->organization_id)->count(),
            'seats_total' => $values['seats_total'] ?? 10,
        ]];
    }
}
