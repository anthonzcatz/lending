# Deployment Guide — Hostinger Shared Hosting

Step-by-step procedure for shipping the Laravel API to a Hostinger
shared plan at `lending-api.techfuxion.online`.

> **Ready-made upload package**: `dist/` contains pre-built
> `lending_api.zip`, `public_html.zip`, `lending_seed.sql` and
> `DEPLOY_STEPS.md` (click-by-click hPanel instructions). Follow that
> file for the actual upload; this document is the reference for how
> the package is structured and how to rebuild it.
>
> **Security check:** the current bundle was rebuilt from the patched
> production lockfile and `composer audit --no-dev` reports no advisories.
> Re-run the audit and rebuild the archive after any future dependency change.

## 1. Prepare the API build locally

```bat
cd C:\app\LENDING\api
composer install --no-dev --optimize-autoloader
```

Notes:
- The `auto_prepend_file` override is only needed on THIS dev machine
  (see HOSTING_REQUIREMENTS.md → Local dev caveat).
- Laravel Boost (`laravel/boost`) is a dev-only package — `--no-dev`
  keeps it out of the production bundle.
- Do not include `.env` or `bootstrap/cache/config.php` in the upload
  archive. Preserve the server `.env`; after changing it, remove any stale
  config cache or rebuild it on the server using production values.
- Upload only `dist/lending_api.zip`, not the local `dist/lending_api/`
  staging directory.

## 2. Directory layout on the server

Upload the Laravel app OUTSIDE the web root, and only `public/`
contents into the subdomain docroot:

```
/home/u843921121/domains/lending-api.techfuxion.online/
├── lending_api/            ← Laravel app (outside the webroot)
│   ├── app/ bootstrap/ config/ database/ routes/ storage/ vendor/
│   ├── artisan
│   └── .env                ← production env (see §4)
└── public_html/
    ├── index.php           ← from api/public/index.php (edited, §3)
    ├── .htaccess           ← from api/public/.htaccess
    ├── favicon.ico  robots.txt
    └── storage -> (symlink to lending_api/storage/app/public, §5)
```

## 3. Patch `public/index.php` paths

In the docroot copy of `index.php`, point at the app directory:

```php
require __DIR__.'/../lending_api/vendor/autoload.php';
$app = require_once __DIR__.'/../lending_api/bootstrap/app.php';
```

(Adjust the relative depth to your actual layout.)

## 4. Production `.env`

Create `.env` in `lending_api/` (never inside the docroot):

```
APP_NAME="Lending API"
APP_ENV=production
APP_DEBUG=false
APP_KEY=                    # generate locally: php artisan key:generate --show
APP_URL=https://lending-api.techfuxion.online
APP_TIMEZONE=Asia/Manila
SANCTUM_TOKEN_EXPIRATION=43200

DB_CONNECTION=mysql
DB_HOST=localhost           # Hostinger shared MySQL is 'localhost'
DB_PORT=3306
DB_DATABASE=u843921121_lending
DB_USERNAME=u843921121_lendinguname
DB_PASSWORD=<enter-current-password-from-hPanel>

SESSION_DRIVER=database
CACHE_STORE=database
QUEUE_CONNECTION=database
FILESYSTEM_DISK=local
```

Keep the real database password only in hPanel and the server `.env`.
Never put it in this guide or in the upload archive. If the server has
`bootstrap/cache/config.php`, update/remove that cache after changing `.env`.

## 5. Storage + uploads

- Run once: `php artisan storage:link` (SSH or Hostinger's cron job:
  `cd ~/lending_api && php artisan storage:link`).
- If symlinks are disallowed, copy `storage/app/public/` into the
  docroot and set `FILESYSTEM_DISK` + the `url` in
  `config/filesystems.php` accordingly.
- Borrower documents use the `private` disk under `storage/app/` —
  they are never web-accessible and are served only through the
  authenticated download endpoint.

## 6. Database migration

With SSH:

```sh
cd ~/domains/lending-api.techfuxion.online/lending_api
php artisan migrate --force
```

Without SSH, use a temporary one-off hPanel cron job. Select **Custom**,
not **PHP** — hPanel's PHP cron mode uses `/usr/bin/php`, which can be an
older CLI version than the website. The production PHP 8.4 binary is
`/opt/alt/php84/usr/bin/php`.

1. hPanel → **Advanced → Cron Jobs** → create a custom cron job running
   every minute temporarily:

   ```sh
   /opt/alt/php84/usr/bin/php /home/u843921121/domains/lending-api.techfuxion.online/lending_api/artisan migrate --force >> /home/u843921121/domains/lending-api.techfuxion.online/lending_api/storage/logs/migration-deploy.log 2>&1
   ```

2. Wait 2–3 minutes, then open
   `lending_api/storage/logs/migration-deploy.log` in File Manager and
   confirm the expected migrations were applied.
3. Delete only this temporary migration cron job. Keep the scheduler and
   queue cron jobs from §7.

Do not run `db:seed` against an existing production database. The
`dist/lending_seed.sql` file contains demo data and is only for a new or
empty database.

Before running the integrity migration on an existing database, take a
backup and confirm there are no duplicate business document numbers. In
phpMyAdmin, every one of these checks must return zero rows:

```sql
SELECT organization_id, loan_no, COUNT(*) c FROM loans GROUP BY organization_id, loan_no HAVING c > 1;
SELECT organization_id, reference_no, COUNT(*) c FROM borrowers GROUP BY organization_id, reference_no HAVING c > 1;
SELECT organization_id, receipt_no, COUNT(*) c FROM payments WHERE receipt_no IS NOT NULL GROUP BY organization_id, receipt_no HAVING c > 1;
SELECT organization_id, entry_no, COUNT(*) c FROM journal_entries GROUP BY organization_id, entry_no HAVING c > 1;
SELECT organization_id, investor_id, period, COUNT(*) c FROM profit_distributions GROUP BY organization_id, investor_id, period HAVING c > 1;
```

If any row is returned, stop and correct the duplicate records before
running the migration; otherwise MySQL will correctly refuse to create the
protective unique indexes.

## 7. Cron jobs (hPanel → Advanced → Cron Jobs)

Create these as **Custom** cron jobs so the correct PHP 8.4 CLI binary is
used:

```
* * * * * /opt/alt/php84/usr/bin/php /home/u843921121/domains/lending-api.techfuxion.online/lending_api/artisan schedule:run >> /dev/null 2>&1
*/5 * * * * /opt/alt/php84/usr/bin/php /home/u843921121/domains/lending-api.techfuxion.online/lending_api/artisan queue:work --stop-when-empty --max-time=240 >> /dev/null 2>&1
```

## 8. Pointing the Flutter app

Rebuild the app with the production API URL:

```bat
flutter build apk --release --dart-define=API_BASE_URL=https://lending-api.techfuxion.online/api/v1
```

Release builds use the local upload signing key when both
`android/key.properties` and `android/app/upload-keystore.jks` are present.
Those files are intentionally gitignored because they control whether future
Android updates are accepted as coming from the same publisher. Back up both
files, including the keystore and key passwords, in a password manager or
encrypted offline backup. Never commit them or send them through chat/email.
If they are lost, existing phones cannot be updated to a differently signed
APK without uninstalling the app first; if the app is later published, losing
the key can make normal store updates impossible.

## 9. Post-deploy smoke tests

Send an authenticated `POST` to
`https://lending-api.techfuxion.online/api/v1/auth/login`, then verify
`/auth/me`, `/borrowers`, and `/analytics/dashboard` with the returned
Bearer token. Seeded accounts require a password change on first sign-in.
