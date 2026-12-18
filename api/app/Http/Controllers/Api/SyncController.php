<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Lightweight organization-scoped change fingerprint for near-real-time
 * client synchronization. It exposes only an opaque hash — never record
 * contents or counts — so clients can cheaply detect that another user
 * changed shared operational data and refresh their current views.
 */
class SyncController extends Controller
{
    public function status(Request $request)
    {
        $user = $request->user();

        $revision = (int) DB::table('organization_sync_revisions')
            ->where('organization_id', $user->organization_id)
            ->value('revision');
        $notifications = DB::table('notifications')
            ->where('notifiable_type', User::class)
            ->where('notifiable_id', $user->id);

        return ['data' => [
            'revision' => hash('sha256', json_encode([
                'organization_revision' => $revision,
                'notifications' => (int) (clone $notifications)->count(),
                'unread_notifications' => (int) (clone $notifications)
                    ->whereNull('read_at')
                    ->count(),
            ]) ?: ''),
            'server_time' => now()->toIso8601String(),
        ]];
    }
}
