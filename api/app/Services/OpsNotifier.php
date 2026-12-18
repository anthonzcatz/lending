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
        ?int $branchId = null,
        ?string $permission = null,
        bool $includeUnrestricted = true,
    ): void {
        try {
            $users = User::withoutGlobalScopes()
                ->where('organization_id', $organizationId)
                ->whereNull('disabled_at')
                ->where(function ($branchQuery) use ($branchId, $includeUnrestricted) {
                    if ($branchId !== null && ! $includeUnrestricted) {
                        $branchQuery->where('branch_id', $branchId);

                        return;
                    }

                    $branchQuery->where(function ($central) {
                        $central->where('role', 'admin')
                            ->orWhereNull('branch_id');
                    });
                    if ($branchId !== null) {
                        $branchQuery->orWhere('branch_id', $branchId);
                    }
                })
                ->get()
                ->when(
                    $permission !== null,
                    fn ($users) => $users->filter(
                        fn (User $user) => $user->hasPermission($permission),
                    ),
                );

            if ($users->isEmpty()) {
                return;
            }

            Notification::send(
                $users,
                new OpsNotification($type, $title, $body, $loanId, $paymentId, $extra),
            );
            SyncRevision::bump($organizationId);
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
        ?string $digestScope = null,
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
            ->when(
                $digestScope !== null,
                fn ($query) => $query->whereJsonContains('data->digest_scope', $digestScope),
            )
            ->exists();
    }
}
