# Deployment Guide — Hostinger Shared Hosting

Step-by-step procedure for shipping the Laravel API to a Hostinger
shared plan at `api.jdco.online`.

> **Ready-made upload package**: `dist/` contains pre-built
> `lending_api.zip`, `public_html.zip`, `lending_seed.sql` and
> `DEPLOY_STEPS.md` (click-by-click hPanel instructions). Follow that
> file for the actual upload; this document is the reference for how
> the package is structured and how to rebuild it.

## 1. Prepare the API build locally

```bat
cd C:\app\LENDING\api
composer install --no-dev --optimize-autoloader
php -d auto_prepend_file= artisan config:cache
```

Notes:
- The `auto_prepend_file` override is only needed on THIS dev machine
  (see HOSTING_REQUIREMENTS.md → Local dev caveat).
- Laravel Boost (`laravel/boost`) is a dev-only package — `--no-dev`
  keeps it out of the production bundle.
- `php artisan config:cache` bakes config into
  `bootstrap/cache/config.php`. Upload AFTER running it, and set every
  production value in the server `.env` first or cache again on the
  server (if you have SSH).

## 2. Directory layout on the server

Upload the Laravel app OUTSIDE the web root, and only `public/`
contents into the subdomain docroot:

```
/home/u000000000/
├── lending_api/            ← whole project except public/  (FTP/SFTP upload)
│   ├── app/ bootstrap/ config/ database/ routes/ storage/ vendor/
│   ├── artisan
│   └── .env                ← production env (see §4)
└── domains/api.jdco.online/public_html/
    ├── index.php           ← from api/public/index.php (edited, §3)
    ├── .htaccess           ← from api/public/.htaccess
    ├── favicon.ico  robots.txt
    └── storage -> (symlink to lending_api/storage/app/public, §5)
```

## 3. Patch `public/index.php` paths

In the docroot copy of `index.php`, point at the app directory:

```php
require __DIR__.'/../../lending_api/vendor/autoload.php';
$app = require_once __DIR__.'/../../lending_api/bootstrap/app.php';
```

(Adjust the relative depth to your actual layout.)

## 4. Production `.env`

Create `.env` in `lending_api/` (never inside the docroot):

```
APP_NAME="Lending API"
APP_ENV=production
APP_DEBUG=false
APP_KEY=                    # generate locally: php artisan key:generate --show
APP_URL=https://api.jdco.online

DB_CONNECTION=mysql
DB_HOST=localhost           # Hostinger shared MySQL is 'localhost'
DB_PORT=3306
DB_DATABASE=u000000000_lending
DB_USERNAME=u000000000_lending_user
DB_PASSWORD=<strong-password>

SESSION_DRIVER=database
CACHE_STORE=database
QUEUE_CONNECTION=database
FILESYSTEM_DISK=local
```

Then, on the server (SSH) or via the file manager terminal:
`php artisan config:cache` to rebuild the cached config.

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

```sh
cd ~/lending_api
php artisan migrate --force
php artisan db:seed --force   # demo data only — skip for a clean install
```

If no SSH: run migrations once locally against a staging dump, export
the SQL via phpMyAdmin, and import it into the Hostinger MySQL panel.

## 7. Cron jobs (hPanel → Advanced → Cron Jobs)

```
* * * * * php /home/u000000000/lending_api/artisan schedule:run >> /dev/null 2>&1
*/5 * * * * php /home/u000000000/lending_api/artisan queue:work --stop-when-empty --max-time=240 >> /dev/null 2>&1
```

## 8. Pointing the Flutter app

Rebuild the app with the production API URL:

```bat
flutter build apk --release --dart-define=API_BASE_URL=https://api.jdco.online/api/v1
```

## 9. Post-deploy smoke tests

```sh
curl -X POST https://api.jdco.online/api/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"admin@lending.test","password":"password123"}'
```

Expect a JSON payload with `access_token`. Then check `/auth/me`,
`/borrowers`, `/analytics/dashboard` with the returned `Bearer` token.
