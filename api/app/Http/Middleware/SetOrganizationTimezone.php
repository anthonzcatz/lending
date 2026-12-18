<?php

namespace App\Http\Middleware;

use Closure;
use DateTimeZone;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;
use Throwable;

/**
 * Apply the tenant's configured timezone before controllers compute
 * "today", overdue buckets, or collection windows. The app remains UTC
 * in console/queue contexts; organization-aware jobs pass explicit dates.
 */
class SetOrganizationTimezone
{
    /**
     * Handle an incoming request.
     *
     * @param  Closure(Request): (Response)  $next
     */
    public function handle(Request $request, Closure $next): Response
    {
        $originalTimezone = date_default_timezone_get();
        $originalConfigTimezone = config('app.timezone');
        $timezone = $request->user()?->organization?->timezone;

        try {
            if (is_string($timezone) && $timezone !== '') {
                try {
                    new DateTimeZone($timezone);
                    config(['app.timezone' => $timezone]);
                    date_default_timezone_set($timezone);
                } catch (Throwable) {
                    // Invalid legacy values safely fall back to the app default.
                }
            }

            return $next($request);
        } finally {
            config(['app.timezone' => $originalConfigTimezone]);
            date_default_timezone_set($originalTimezone);
        }
    }
}
