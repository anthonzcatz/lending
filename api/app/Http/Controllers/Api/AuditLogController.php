<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use Illuminate\Http\Request;

class AuditLogController extends Controller
{
    /**
     * Paginated audit trail for the organization. Newest first.
     * Filters: module (action prefix), action, user_id, subject_type,
     * subject_id, from/to dates, free-text search.
     */
    public function index(Request $request)
    {
        abort_unless(
            in_array('*', $request->user()->resolvedPermissions())
                || in_array('audit.view', $request->user()->resolvedPermissions()),
            403,
        );
        abort_unless(
            $request->user()->branchRestriction() === null,
            403,
            'Organization audit logs are only available to users without a branch restriction.',
        );

        $query = ActivityLog::query()
            ->with('user:id,name,email,role')
            ->latest('id');

        if ($module = $request->string('module')->trim()->toString()) {
            $query->where('action', 'like', $module.'.%');
        }
        if ($action = $request->string('action')->trim()->toString()) {
            $query->where('action', $action);
        }
        if ($userId = $request->integer('user_id')) {
            $query->where('user_id', $userId);
        }
        if ($type = $request->string('subject_type')->trim()->toString()) {
            $query->where('subject_type', $type);
            if ($id = $request->integer('subject_id')) {
                $query->where('subject_id', $id);
            }
        }
        if ($from = $request->date('from')) {
            $query->where('created_at', '>=', $from->startOfDay());
        }
        if ($to = $request->date('to')) {
            $query->where('created_at', '<=', $to->endOfDay());
        }
        if ($search = $request->string('search')->trim()->toString()) {
            $query->where(function ($q) use ($search) {
                $q->where('action', 'like', "%{$search}%")
                    ->orWhere('meta', 'like', "%{$search}%");
            });
        }

        $paginated = $query->paginate(min(max($request->integer('per_page', 30), 1), 100));

        return [
            'data' => collect($paginated->items())->map(fn (ActivityLog $log) => [
                'id' => $log->id,
                'action' => $log->action,
                'subject_type' => $log->subject_type,
                'subject_id' => $log->subject_id,
                'meta' => $log->meta,
                'ip_address' => $log->ip_address,
                'user_agent' => $log->user_agent,
                'created_at' => $log->created_at?->toIso8601String(),
                'user' => $log->user ? [
                    'id' => $log->user->id,
                    'name' => $log->user->name,
                    'email' => $log->user->email,
                    'role' => $log->user->role,
                ] : null,
            ]),
            'meta' => [
                'current_page' => $paginated->currentPage(),
                'last_page' => $paginated->lastPage(),
                'total' => $paginated->total(),
            ],
        ];
    }

    /**
     * Distinct module prefixes for filter dropdowns (loan, payment, auth, …).
     */
    public function modules(Request $request)
    {
        abort_unless(
            in_array('*', $request->user()->resolvedPermissions())
                || in_array('audit.view', $request->user()->resolvedPermissions()),
            403,
        );
        abort_unless(
            $request->user()->branchRestriction() === null,
            403,
            'Organization audit logs are only available to users without a branch restriction.',
        );

        $modules = ActivityLog::query()
            ->select('action')
            ->distinct()
            ->pluck('action')
            ->map(fn ($a) => explode('.', $a)[0])
            ->unique()
            ->sort()
            ->values();

        return ['data' => $modules];
    }
}
