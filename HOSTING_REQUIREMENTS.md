# Hosting Requirements

Minimum server requirements for the Lending Management System API
(`api/`), targeting budget shared hosting (e.g. Hostinger Premium /
Business shared plans) with no SSH guarantee.

## Server stack

| Requirement | Minimum | Notes |
|---|---|---|
| PHP | 8.2+ (8.3+ recommended) | Laravel 13 requires PHP ≥ 8.2 |
| MySQL / MariaDB | MySQL 5.7+ / MariaDB 10.4+ | InnoDB engine; app uses `utf8mb4` |
| Web server | Apache + `mod_rewrite` or LiteSpeed | `public/` must be the docroot |
| HTTPS | Required | Sanctum tokens must never travel over HTTP in production |
| Composer | Not required on the server | Upload `vendor/` built locally (see DEPLOYMENT.md) |

## PHP extensions

Required by Laravel 13 + this app: `bcmath`, `ctype`, `curl`, `dom`,
`fileinfo`, `filter`, `intl`, `mbstring`, `openssl`, `pdo`,
`pdo_mysql`, `tokenizer`, `xml`, `zip`, `gd` (or `imagick`) for image
documents, `sodium` (encryption).

## Cron / scheduler

The API uses the Laravel scheduler for daily jobs (overdue-loan
marking, notification cleanup, scheduled profit-distribution
reminders). On shared hosting, add a cron entry:

```
* * * * * cd /home/<user>/api && php artisan schedule:run >> /dev/null 2>&1
```

On Hostinger, verify that the cron PHP CLI matches or exceeds the required
application PHP version. If the default `/usr/bin/php` is older, create the
entry as a **Custom** cron job and use the versioned binary instead, for
example `/opt/alt/php84/usr/bin/php` for PHP 8.4.

If the plan limits cron to 15-minute granularity, a 15-minute interval
is acceptable — the scheduled tasks are daily anyway.

## Queue worker

`QUEUE_CONNECTION=database` is the default — jobs are stored in the
`jobs` table and no Redis/Supervisor is needed. Drain the queue from
the same cron entry (bounded so it can't run forever):

```
* * * * * cd /home/<user>/api && php artisan queue:work --stop-when-empty --max-time=50 >> /dev/null 2>&1
```

Alternatively configure `QUEUE_CONNECTION=sync` in `.env` if immediate
execution is preferred (simpler, slightly slower request paths).

## Filesystem layout (shared hosting)

```
/home/<user>/
├── api/                  ← Laravel app root (NOT web-accessible)
│   ├── app/  bootstrap/  config/  database/  routes/  storage/
│   └── public_html_app/  ← see DEPLOYMENT.md (moved out of public/)
├── .env                  ← kept OUTSIDE the web root
└── public_html/  (or subdomains domain.com)
    ├── index.php         ← the API front controller
    ├── .htaccess
    └── build/  storage symlinks etc.
```

The one-time `php artisan storage:link` creates
`public/storage → storage/app/public`. On hosts without symlink
support, copy `storage/app/public` into the docroot and update the
`filesystems.php` public-disk `url` (see DEPLOYMENT.md).

## Database

- One MySQL database per deployment, e.g. `u000000000_lending`.
- `DB_HOST` on Hostinger is `localhost` (shared socket) — do **not**
  use `127.0.0.1` if the plan's MySQL listens on a socket only.
- All writes go through transactions for financial posting; InnoDB is
  required (MyISAM lacks transactions/FKs).

## Security requirements (§A)

- Sanctum Bearer tokens — clients send `Authorization: Bearer <token>`.
- Every tenant-scoped table carries `organization_id` enforced by a
  global scope; API responses never leak cross-org rows.
- Financial endpoints log to `activity_logs`.
- Uploaded borrower documents go to the `private` disk under
  `storage/app/` — never into the public web root.
- `APP_ENV=production`, `APP_DEBUG=false` on the server.

## Local dev caveat (this machine)

This dev machine's `C:\php\php.ini` sets
`auto_prepend_file = C:\xampp\config\cstdc_env_setup.php` (a different
project's env injector). It overrides `DB_HOST`. Prefix artisan/PHP
CLI commands with `php -d auto_prepend_file=`, e.g.:

```
php -d auto_prepend_file= artisan migrate:fresh --seed
php -d auto_prepend_file= -S 127.0.0.1:8000 -t public \
    "vendor\laravel\framework\src\Illuminate\Foundation\resources\server.php"
```

(That `-S` form replaces `php artisan serve`, whose child process
would not inherit the `-d` flag.)
