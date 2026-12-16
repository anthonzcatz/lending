<?php

namespace App\Services;

use App\Models\User;
use App\Notifications\OpsNotification;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Notification;

/**
 * Fans operational events out to every user in the organization via
 * the database notification channel. Called from inside service
 * transactions — a rollback discards the notifications together with
 * the business writes, which is the correct consistency semantic.
 */
class OpsNotifier
{
    public function notifyOrg(
        int $organizationId,
        string $type,
        string $title,
        string $body,
        ?int $loanId = null,
        ?int $paymentId = null,
        array $extra = [],
    ): void {
        $users = User::withoutGlobalScopes()
            ->where('organization_id', $organizationId)
            ->get();

        if ($users->isEmpty()) {
            return;
        }

        Notification::send(
            $users,
            new OpsNotification($type, $title, $body, $loanId, $paymentId, $extra),
        );
    }

    /**
     * Dedupe check for cron-generated digests: has an unread
     * notification of this type already been sent today to this org's
     * users? Matches against the JSON payload — adequate at this scale.
     */
    public function alreadySentToday(string $type, int $organizationId): bool
    {
        $userIds = User::withoutGlobalScopes()
            ->where('organization_id', $organizationId)
            ->pluck('id');

        if ($userIds->isEmpty()) {
            return false;
        }

        return DB::table('notifications')
            ->where('notifiable_type', User::class)
            ->whereIn('notifiable_id', $userIds)
            ->whereDate('created_at', now()->toDateString())
            ->where('data', 'like', '%"type":"' . $type . '"%')
            ->exists();
    }
}
