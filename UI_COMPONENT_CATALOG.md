# UI Component Catalog

Reusable widgets in `lib/core/widgets/`. All consume the design-token
system (`lib/core/theme/`): `AppColors`, `AppTypography` (WorkSans),
`AppSpacing` (4-pt grid), `AppRadius`, `AppShadows`, `AppDimensions`
(breakpoints 600 / 840) — never inline values.

## Scaffold & layout

| Widget | File | Purpose |
|---|---|---|
| `AppPageScaffold` | app_page_scaffold.dart | Page frame: title, `maxWidth` content clamp, `onRefresh` pull-to-refresh, optional FAB/actions |
| `AppSectionHeader` | app_cards.dart | Section title + optional trailing action |
| `NotFoundPage` | not_found_page.dart | GoRouter `errorBuilder` fallback |

## Async state widgets (mandatory states)

| Widget | File | Purpose |
|---|---|---|
| `AppLoadingState` | app_states.dart | Skeleton/spinner block, `height`-sized |
| `AppEmptyState` | app_states.dart | Icon + title + message + optional action |
| `AppErrorState` | app_states.dart | Error message + `onRetry` button |

Every async list/detail uses `AsyncValue.when(loading:, error:, data:)`
with these — no ad-hoc `CircularProgressIndicator`.

## Inputs

| Widget | File | Purpose |
|---|---|---|
| `AppTextField` | app_fields.dart | Label + hint + validator + prefix icon |
| `AppSearchField` | app_fields.dart | Debounced search (uses `AppConfig.searchDebounce`) |
| `AppDropdown<T>` | app_fields.dart | Labeled dropdown |
| `AppDatePicker` | app_fields.dart | Date input w/ picker |
| `AppFilterPanel` + `AppFilterOption` | app_filter_panel.dart | Multi-filter chips/dropdowns, `values` map + `onChanged`/`onClear` |

## Buttons

| Widget | File | Purpose |
|---|---|---|
| `AppPrimaryButton` | app_buttons.dart | Filled action (loading + disabled states) |
| `AppSecondaryButton` | app_buttons.dart | Outlined action |
| `AppIconButton` | app_buttons.dart | Icon action w/ tooltip |

## Content display

| Widget | File | Purpose |
|---|---|---|
| `AppStatusBadge` | app_badges.dart | Colored status pill (active/pending/overdue/settled/reversed…) |
| `AppAmountDisplay` | app_badges.dart | ₱-formatted amount w/ emphasis variants |
| `AppSummaryCard` | app_cards.dart | KPI card: label, value, icon, optional delta |
| `AppTransactionTile` | app_cards.dart | List row: icon, title, subtitle, amount, status |
| `AppDataTable` + `AppTableColumn` | app_data_table.dart | Declarative column table (label, flex, numeric, value fn) |
| `AppPagination` | app_pagination.dart | Page controls wired to `Paginated<T>` |

## Charts (fl_chart wrappers)

| Widget | File | Purpose |
|---|---|---|
| `AppChartContainer` | app_chart_container.dart | Card frame: title + subtitle + trailing + body |
| `AppLineChart` | app_charts.dart | Trend line (collection trends) |
| `AppBarChart` | app_charts.dart | Bar series (aging, performance) |
| `AppDonutChart` | app_charts.dart | Distribution donut + legend |
| `AppSeriesChart` | app_charts.dart | API `ChartSeries` renderer — `type: line/bar/donut` + points |

## Dialogs & guards

| Widget | File | Purpose |
|---|---|---|
| `AppConfirmationDialog` | app_dialogs.dart | Title/message/confirm — **required before every financial post** |
| `UnsavedChangesGuard` | app_dialogs.dart | `PopScope` dirty-form intercept |
| `AppBottomSheet` | app_dialogs.dart | Modal sheet frame (filters, add-expense) |

## Adaptive shell

`AppShell` (`lib/core/router/app_shell.dart`) — `NavigationBar` <600,
`NavigationRail` 600–839, sidebar ≥840; driven by
`StatefulNavigationShell`.

## Conventions enforced

- Every screen consumes `AsyncValue.when` + state widgets.
- Pesos format via `Formatters.peso` / `pesoCompact` — never raw `₱`.
- Confirm dialogs before posting payments/reversals/capital/distributions.
- Defensive `Map` readers for API payloads (mixed int/string/num fields).
- `ref.invalidate(provider)` then `.future` for refresh actions.
