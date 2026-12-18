<?php

namespace App\Models;

use App\Models\Concerns\BelongsToOrganization;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class ActivityLog extends Model
{
    use BelongsToOrganization;

    /**
     * Keys that must never be written to the audit trail — passwords,
     * tokens, and anything else a leak of the log table would expose.
     */
    private const SENSITIVE_KEYS = [
        'password', 'password_confirmation', 'current_password',
        'token', 'access_token', 'api_token', 'api_key', 'secret', 'pin',
    ];

    protected $fillable = [
        'organization_id', 'user_id', 'action',
        'subject_type', 'subject_id', 'meta',
        'ip_address', 'user_agent',
    ];

    protected $casts = ['meta' => 'array'];

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public static function record(string $action, ?string $type = null, ?int $id = null, array $meta = [], ?int $orgId = null, ?int $userId = null): void
    {
        $request = app()->bound('request') ? request() : null;

        static::create([
            'organization_id' => $orgId ?? auth()->user()?->organization_id,
            'user_id' => $userId ?? auth()->id(),
            'action' => $action,
            'subject_type' => $type,
            'subject_id' => $id,
            'meta' => static::sanitize($meta),
            'ip_address' => $request?->ip(),
            'user_agent' => $request ? substr((string) $request->userAgent(), 0, 500) : null,
        ]);
    }

    /**
     * Build a before/after diff of a just-saved model's changed fields.
     * Eloquent syncs the original state after save, so callers pass a
     * snapshot captured before the update whenever accuracy matters.
     *
     * @param  array<string, mixed>|null  $before
     */
    public static function diff(Model $model, ?array $before = null): array
    {
        $before ??= $model->getOriginal();
        $changes = [];
        foreach (array_keys($model->getChanges()) as $key) {
            if (in_array($key, ['updated_at', 'remember_token'], true)) {
                continue;
            }
            $changes[$key] = [
                'from' => $before[$key] ?? null,
                'to' => $model->getAttribute($key),
            ];
        }

        return $changes;
    }

    /**
     * Strip sensitive keys recursively so credentials never land in the log.
     */
    public static function sanitize(array $data): array
    {
        foreach ($data as $key => $value) {
            $normalizedKey = strtolower((string) $key);
            $isSensitive = in_array($normalizedKey, self::SENSITIVE_KEYS, true)
                || str_ends_with($normalizedKey, '_password')
                || str_ends_with($normalizedKey, '_token')
                || str_ends_with($normalizedKey, '_secret')
                || str_ends_with($normalizedKey, '_key') && $normalizedKey !== 'idempotency_key';
            if ($isSensitive) {
                $data[$key] = '[redacted]';
            } elseif (is_array($value)) {
                $data[$key] = static::sanitize($value);
            }
        }

        return $data;
    }
}
