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

    public function users(Request $request)
    {
        $query = User::query();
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
                'permissions' => $u->resolvedPermissions(),
            ]);
    }

    /**
     * Roles = the static permission map; custom grants live on users.
     */
    public function roles()
    {
        return ['data' => [
            ['name' => 'admin', 'permissions' => ['*']],
            ['name' => 'manager', 'permissions' => [
                'loans.view', 'loans.create', 'loans.approve', 'loans.restructure', 'loans.writeoff',
                'borrowers.view', 'borrowers.create', 'borrowers.edit',
                'payments.view', 'payments.record', 'payments.reverse',
                'investors.view', 'investors.manage', 'accounting.view',
                'accounting.manage', 'reports.view', 'settings.manage',
                'users.manage', 'expenses.manage',
            ]],
            ['name' => 'collector', 'permissions' => [
                'loans.view', 'borrowers.view', 'payments.view',
                'payments.record', 'collections.view',
            ]],
            ['name' => 'staff', 'permissions' => [
                'loans.view', 'borrowers.view', 'payments.view',
            ]],
        ]];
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
