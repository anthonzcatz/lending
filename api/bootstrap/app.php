<?php

use App\Http\Middleware\EnsureAccountUsable;
use App\Http\Middleware\EnsurePermission;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Request;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        // Shared hosting: trust the proxy so HTTPS URLs and client IPs
        // resolve correctly behind Hostinger's load balancer (§A3).
        $middleware->trustProxies(at: '*');

        // API-only backend: there is no web login page. Laravel's default
        // guest redirect calls route('login'), which does not exist here —
        // unauthenticated probes without a JSON Accept header crashed into
        // a 500 instead of a clean 401.
        $middleware->redirectGuestsTo(null);

        $middleware->alias([
            'account.usable' => EnsureAccountUsable::class,
            'permission' => EnsurePermission::class,
        ]);
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        $exceptions->shouldRenderJsonWhen(
            fn (Request $request) => $request->is('api/*') || $request->expectsJson(),
        );
    })->create();
