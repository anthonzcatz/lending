# Navigation Map

Routing is centralized in `lib/core/router/`:

- `routes.dart` — canonical `Routes.*` path constants + helpers
  (`Routes.loanDetail(id)`, `Routes.paymentReceipt(id)`, …)
- `app_router.dart` — `appRouterProvider` builds the `GoRouter`:
  auth redirect, role guards, `StatefulShellRoute.indexedStack`
- `app_shell.dart` — `AppShell` adaptive primary nav

## Primary navigation (5 branches, §B3)

| Branch | Route | Adaptive presentation |
|---|---|---|
| Home | `/home` | compact <600 → bottom `NavigationBar` |
| Loans | `/loans` | medium 600–839 → `NavigationRail` |
| Borrowers | `/borrowers` | expanded ≥840 → persistent sidebar |
| Collections | `/collections` | (breakpoints via `AppDimensions`) |
| More | `/more` | |

Branch state is preserved by `StatefulShellRoute.indexedStack` —
switching sections never resets a branch's stack or scroll position.

## Auth guard + role guards

- `AuthStatus.unknown` (token restore in flight) → stay on `/login`
- `unauthenticated` → always `/login`
- `authenticated` on `/login` → `/home`
- Collectors (`!user.isManager`) are bounced to `/home` for any
  manager-only prefix:
  `/more/investors`, `/more/profit-*`, `/more/accounting`,
  `/more/expenses`, `/more/reports`, `/more/settings`
- `errorBuilder` → `NotFoundPage` (deep-link safety, §B5)

## Deep links & path parameters

All id routes parse `state.pathParameters['id']` → int (invalid → 0).
Query params used: `payment-allocation?loan_id=&amount=`,
`general-ledger?account_id=`, `bank-reconciliation?account_id=`.

Examples of deep links that land correctly after login:
`/loans/7/schedule`, `/borrowers/3/documents`,
`/collections/payments/12/receipt`, `/more/investors/2/statement`,
`/more/reports/financial`.

## Drill-through conventions

- Dashboard chart cards and "recent activity" rows carry a `route`
  field from the API (`/collections/payments/{id}/receipt`,
  `/collections/{id}`) — tapping navigates via `context.push`.
- List → detail → action pages push onto the same branch stack so
  the bottom nav stays visible and Back returns to the list.

## Route table

See `lib/core/router/routes.dart` for the canonical list (~60 paths):
home branch (4), loans branch (10), borrowers branch (7),
collections branch (10), more branch (29 incl. investors, profit
sharing, accounting, expenses, reports, notifications, settings).
