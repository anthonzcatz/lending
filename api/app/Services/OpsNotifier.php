<?php

namespace App\Services;

use App\Models\User;
use App\Notifications\OpsNotification;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Notification;
use Throwable;

/**
 * Fans operational events out to every user in the organization via
 * the database notification channel. Business events call this after
 * commit so a notification write failure cannot turn a successful
 * financial operation into a misleading API error.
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
        try {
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
        } catch (Throwable $exception) {
            Log::error('Operational notification delivery failed.', [
                'organization_id' => $organizationId,
                'type' => $type,
                'exception_class' => $exception::class,
            ]);
        }
    }

    /**
     * Check for any matching cron digest, read or unread, sent on date.
     */
    public function alreadySentToday(
        string $type,
        int $organizationId,
        ?string $date = null,
    ): bool {
        $date ??= now()->toDateString();
        $userIds = User::withoutGlobalScopes()
            ->where('organization_id', $organizationId)
            ->pluck('id');

        if ($userIds->isEmpty()) {
            return false;
        }

        return DB::table('notifications')
            ->where('notifiable_type', User::class)
            ->whereIn('notifiable_id', $userIds)
            ->whereJsonContains('data->type', $type)
            ->whereJsonContains('data->date', $date)
            ->exists();
    }
}
