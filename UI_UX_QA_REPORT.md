# UI/UX QA Report

Verification performed against `flutter analyze` + a live web-server
run (`flutter run -d web-server`) and the seeded Laravel API
(`php -d auto_prepend_file= -S 127.0.0.1:8000 …server.php`).

## Static analysis

- `flutter analyze` → **0 issues** (13 errors fixed during bring-up:
  cascade on nullable, `CupertinoPageTransitionsBuilder` moved to
  `flutter/cupertino.dart` in Flutter 3.44, `ConsumerState.build`
  signature, missing `list_query.dart` import, `String?`→`String`
  field promotion, unused variable, stale template `widget_test.dart`,
  plus `dart fix --apply` cosmetics).
- `flutter test` → **1/1 passing** (app smoke test w/ `ProviderScope`).

## API integration checks (live, seeded demo data)

| Area | Result |
|---|---|
| `POST /auth/login` → token | ✅ `access_token` returned (admin@lending.test) |
| `/auth/me` | ✅ |
| List endpoints (borrowers, loans, payments, investors, expenses, users) | ✅ paginated JSON |
| `POST /payments/preview` → `POST /payments` | ✅ waterfall split (₱5,000 → ₱4,933 interest + ₱67 principal, `RCPT-2026-000020`) |
| `/analytics/dashboard` + `/analytics/charts/*` (all 12 §D3 keys) | ✅ series + KPIs |
| `/collections/dashboard` `/due` `/overdue` | ✅ |
| `/accounting/*` (accounts, journal, ledger, cash-position, banks, reconciliation) | ✅ |
| `/reports/{loans,collections,investors,financial,profitability}` | ✅ summary + rows |
| `/settings/*`, `/branches`, `/users`, `/roles`, `/notifications` | ✅ |

Bugs found & fixed during verification:
- `auto_prepend_file` (XAMPP `cstdc_env_setup.php`) overriding
  `DB_HOST` → documented workaround (`-d auto_prepend_file=`).
- Seeder: `organization_id` null in `payments`/`activity_logs` when no
  auth context → `PaymentService::post` now inherits `organization_id`
  from the loan; `ActivityLog::record` accepts `$orgId`.
- `Request::string()->trim()` returns truthy `Stringable` → fixed 26
  sites across 9 controllers (filters previously hid all rows).
- `Loan::next_due_amount` accessor: `ONLY_FULL_GROUP_BY` violation on
  aggregate + `ORDER BY` → now returns the next unpaid installment's
  remainder; both due-date/amount accessors share one query per loan.
- `AnalyticsController` `recentTransactions`/`upcomingCollections`/
  `overdueAccounts` returning `Collection` under `: array` → `->all()`.
- `ReportController::financialReport` called `paginate()` on a
  `Collection` → `LengthAwarePaginator`.
- `JournalEntry` accessor names collided with relation names → renamed
  appended attrs to `debit_account_name` / `credit_account_name`.

## Screen verification

- **Login page renders** (dark scheme, WorkSans, bank mark, Email/
  Password fields, Sign-in button). Screenshot verified via headless
  browser at `localhost:8788`.
- Router: `GoRouter` + `StatefulShellRoute.indexedStack`, 5 branches,
  role guards, `errorBuilder` → `NotFoundPage`, query-param routes.
- Android debug APK builds and deploys (`com.lending.app`) — verified
  against a physical device (`adb reverse tcp:8000 tcp:8000` maps the
  device to the local API).

## Known gaps / follow-ups

- Login validation errors render as soon as the user types + clears a
  field (`autovalidate` on interaction) — acceptable per spec but
  noted.
- `file_picker` plugin still applies the legacy Kotlin Gradle Plugin
  path (build warning; migrate when the plugin ships built-in Kotlin).
- In-app PDF receipt printing (`pdf`/`printing` deps are present) is
  wired in `payment_receipt_page` — verify a real print on-device.
- `paymongo/paymongo_service.dart` remains TEST-key only; swap to live
  keys before any production payment capture.

## Checklist against §B rules

- [x] Dedicated screens per feature (no infinite-scroll-only lists)
- [x] Max 5 primary nav sections; state preserved across switches
- [x] Adaptive nav (bottom nav / rail / sidebar at 600/840 breakpoints)
- [x] Mandatory states: loading / error(+retry) / empty on all lists
- [x] Confirm dialogs before financial operations
- [x] Unsaved-changes guard on forms
- [x] Deep links + role guards + `NotFoundPage`
- [x] ₱ formatting via `Formatters`; design tokens; WorkSans scale
- [x] Analytics: KPI cards + fl_chart series + filters + drill-through
