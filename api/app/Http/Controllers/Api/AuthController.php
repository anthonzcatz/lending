<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\Str;
use Illuminate\Validation\Rules\Password;
use Illuminate\Validation\ValidationException;

class AuthController extends Controller
{
    public function login(Request $request)
    {
        $data = $request->validate([
            'email' => ['required', 'email'],
            'password' => ['required', 'string'],
            'device_name' => ['nullable', 'string', 'max:64'],
        ]);

        $throttleKey = 'login:'.Str::lower((string) $data['email']);
        if (RateLimiter::tooManyAttempts($throttleKey, 5)) {
            $seconds = RateLimiter::availableIn($throttleKey);
            throw ValidationException::withMessages([
                'email' => ["Too many login attempts. Try again in {$seconds} seconds."],
            ]);
        }

        $user = User::where('email', $data['email'])->first();
        if (! $user || ! Hash::check($data['password'], $user->password)) {
            RateLimiter::hit($throttleKey, 600);
            ActivityLog::record('auth.login_failed', 'user', $user?->id, [
                'email' => $data['email'],
                'reason' => ! $user ? 'unknown_email' : 'wrong_password',
            ], $user?->organization_id, $user?->id);

            throw ValidationException::withMessages([
                'email' => ['Invalid credentials.'],
            ]);
        }
        RateLimiter::clear($throttleKey);

        if ($user->disabled_at !== null) {
            ActivityLog::record('auth.login_failed', 'user', $user->id, [
                'email' => $data['email'],
                'reason' => 'account_disabled',
            ], $user->organization_id, $user->id);

            throw ValidationException::withMessages([
                'email' => ['This account has been disabled. Contact your administrator.'],
            ]);
        }

        ActivityLog::record('auth.login', 'user', $user->id, [
            'device_name' => $data['device_name'] ?? 'flutter-app',
        ], $user->organization_id, $user->id);

        $token = $user->createToken($data['device_name'] ?? 'flutter-app')->plainTextToken;
        $expirationMinutes = (int) config('sanctum.expiration');

        return [
            'access_token' => $token,
            'token_type' => 'Bearer',
            'expires_at' => $expirationMinutes > 0
                ? now()->addMinutes($expirationMinutes)->toIso8601String()
                : null,
            'user' => $this->userPayload($user),
        ];
    }

    public function me(Request $request)
    {
        return $this->userPayload($request->user());
    }

    public function logout(Request $request)
    {
        ActivityLog::record('auth.logout', 'user', $request->user()->id);
        $request->user()->currentAccessToken()?->delete();

        return ['message' => 'Signed out'];
    }

    public function changePassword(Request $request)
    {
        $data = $request->validate([
            'current_password' => ['required', 'string'],
            'password' => ['required', 'string', Password::min(8)->letters()->numbers(), 'confirmed', 'different:current_password'],
        ]);

        $user = $request->user();
        if (! Hash::check($data['current_password'], $user->password)) {
            throw ValidationException::withMessages([
                'current_password' => ['Current password is incorrect.'],
            ]);
        }

        $user->update([
            'password' => $data['password'],
            'must_change_password' => false,
        ]);
        $user->tokens()->where('id', '!=', $user->currentAccessToken()?->id)->delete();

        ActivityLog::record('auth.password_changed', 'user', $user->id);

        return ['message' => 'Password updated'];
    }

    private function userPayload(User $user): array
    {
        return [
            'id' => $user->id,
            'name' => $user->name,
            'email' => $user->email,
            'role' => $user->role,
            'branch_id' => $user->branch_id,
            'permissions' => $user->resolvedPermissions(),
            'must_change_password' => (bool) $user->must_change_password,
        ];
    }
}
