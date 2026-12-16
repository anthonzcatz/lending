<?php

namespace App\Notifications;

use Illuminate\Bus\Queueable;
use Illuminate\Notifications\Notification;

/**
 * Single database-channel notification for all operational events.
 * The `data` payload carries type/title/body plus optional loan and
 * payment references — the shape NotificationController serializes.
 */
class OpsNotification extends Notification
{
    use Queueable;

    public function __construct(
        public readonly string $opsType,
        public readonly string $opsTitle,
        public readonly string $opsBody,
        public readonly ?int $loanId = null,
        public readonly ?int $paymentId = null,
        public readonly array $extra = [],
    ) {}

    public function via(object $notifiable): array
    {
        return ['database'];
    }

    public function toArray(object $notifiable): array
    {
        return array_merge([
            'type' => $this->opsType,
            'title' => $this->opsTitle,
            'body' => $this->opsBody,
            'loan_id' => $this->loanId,
            'payment_id' => $this->paymentId,
        ], $this->extra);
    }
}
