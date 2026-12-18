<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class EnsureAccountUsable
{
    /**
     * Handle an incoming request.
     *
     * @param  Closure(Request): (Response)  $next
     */
    public function handle(Request $request, Closure $next): Response
    {
        $user = $request->user();
        if ($user === null) {
            return $next($request);
        }

        if ($user->disabled_at !== null) {
            return response()->json([
                'code' => 'account_disabled',
                'message' => 'This account has been disabled. Contact your administrator.',
            ], 403);
        }

        if (
            $user->must_change_password
            && ! $request->is('api/v1/auth/me', 'api/v1/auth/logout', 'api/v1/auth/password')
        ) {
            return response()->json([
                'code' => 'password_change_required',
                'message' => 'Password change required before using the application.',
            ], 409);
        }

        return $next($request);
    }
}
