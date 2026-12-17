<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;

class NotificationController extends Controller
{
    public function index(Request $request): array
    {
        return ['data' => $request->user()
            ->notifications()
            ->latest()
            ->limit(50)
            ->get()
            ->map(fn ($n) => [
                'id' => $n->id,
                'title' => $n->data['title'] ?? 'Notification',
                'body' => $n->data['body'] ?? '',
                'type' => $n->data['type'] ?? 'info',
                'loan_id' => $n->data['loan_id'] ?? null,
                'payment_id' => $n->data['payment_id'] ?? null,
                'date' => $n->data['date'] ?? null,
                'read_at' => $n->read_at?->toIso8601String(),
                'created_at' => $n->created_at->toIso8601String(),
            ])];
    }

    public function markRead(Request $request, string $id): array
    {
        $n = $request->user()->notifications()->where('id', $id)->firstOrFail();
        $n->markAsRead();

        return ['message' => 'ok'];
    }
}
