# Screen Inventory

All dedicated screens shipped in `lib/features/**/presentation/`,
grouped by module. Every screen follows the shared shell conventions:
`AppPageScaffold`, `AsyncValue.when` with `AppLoadingState` /
`AppErrorState` / `AppEmptyState`, `package:lending_app/` imports,
`ref.invalidate` + `.future` refresh, confirmation dialogs before
financial posts, and dirty-form guards where applicable.

## Auth (1)

| Screen | Route | Notes |
|---|---|---|
| LoginPage | `/login` | Email + password w/ inline validation; posts to `/auth/login` |

## Dashboard / Home branch (4)

| Screen | Route | Notes |
|---|---|---|
| HomeDashboardPage | `/home` | KPI cards + 3 charts + recent activity + quick actions |
| FinancialOverviewPage | `/home/financial-overview` | Income vs expense, principal vs interest charts |
| CollectionAnalyticsPage | `/home/collection-analytics` | Collection trends, collector & branch performance |
| PortfolioAnalyticsPage | `/home/portfolio-analytics` | Portfolio distribution, overdue aging |

## Loans branch (10)

| Screen | Route | Notes |
|---|---|---|
| LoanListPage | `/loans` | Search, status/product filters, pagination |
| LoanApplicationPage | `/loans/apply` | Borrower + product pickers, computed interest preview |
| LoanProductListPage | `/loans/products` | Active product cards |
| LoanProductDetailPage | `/loans/products/:id` | Rate/term/min-max breakdown |
| LoanDetailPage | `/loans/:id` | Balance cards, schedule summary, actions (approve/settle/restructure) |
| LoanApprovalPage | `/loans/:id/approval` | Approve or reject w/ reason |
| LoanSchedulePage | `/loans/:id/schedule` | Full amortization table |
| LoanSettlementPage | `/loans/:id/settlement` | Early-settlement payoff quote + confirm |
| LoanRestructurePage | `/loans/:id/restructure` | New term + rate w/ reason; permission-gated |

## Borrowers branch (6)

| Screen | Route | Notes |
|---|---|---|
| BorrowerListPage | `/borrowers` | Debounced search, status filter, sort, pagination |
| BorrowerFormPage | `/borrowers/new`, `/borrowers/:id/edit` | Create/edit; dirty-form guard |
| BorrowerDetailPage | `/borrowers/:id` | Profile, balances, active loans |
| BorrowerDocumentsPage | `/borrowers/:id/documents` | Upload + download docs |
| BorrowerLoansPage | `/borrowers/:id/loans` | Loan history list |
| BorrowerPaymentHistoryPage | `/borrowers/:id/payments` | Payments list |

## Collections branch (9)

| Screen | Route | Notes |
|---|---|---|
| CollectionDashboardPage | `/collections` | Due-today KPIs + quick actions |
| CollectionListPage | `/collections/list` | Due/overdue installments w/ filters |
| CollectionDetailPage | `/collections/:id` | Loan view w/ schedule + collect action |
| RecordPaymentPage | `/collections/record-payment` | Amount → allocation preview → confirm |
| PaymentAllocationPage | `/collections/payment-allocation?loan_id&amount` | Penalty→interest→principal waterfall preview |
| PaymentHistoryPage | `/collections/payments` | Posted/reversed payments |
| PaymentReceiptPage | `/collections/payments/:id/receipt` | Printable receipt |
| PaymentReversalPage | `/collections/payments/:id/reversal` | Reason + confirm → reversal |
| OverdueAccountsPage | `/collections/overdue` | Aging buckets, days-overdue badges |

## Investors + profit sharing (under More, 7)

| Screen | Route | Notes |
|---|---|---|
| InvestorListPage | `/more/investors` | Capital + share% + profit earned |
| InvestorDetailPage | `/more/investors/:id` | Statement summary + capital actions |
| CapitalTransactionPage | `/more/investors/:id/contribution`, `.../withdrawal` | One form, `isContribution` flag |
| InvestorStatementPage | `/more/investors/:id/statement` | Period statement |
| ProfitSharingPage | `/more/profit-sharing` | Pool + share preview |
| ProfitAllocationPage | `/more/profit-allocation` | Post a period distribution |
| ProfitDistributionPage | `/more/profit-distribution` | Distribution history |

## Accounting (under More, 8)

| Screen | Route | Notes |
|---|---|---|
| AccountingDashboardPage | `/more/accounting` | Cash position, balances, shortcuts |
| ChartOfAccountsPage | `/more/accounting/chart-of-accounts` | COA by type |
| JournalEntryPage | `/more/accounting/journal-entry` | Entries + new-entry form |
| GeneralLedgerPage | `/more/accounting/general-ledger?account_id` | Account picker + ledger lines |
| CashManagementPage | `/more/accounting/cash` | Cash on hand vs bank |
| BankAccountsPage | `/more/accounting/bank-accounts` | Bank accounts list |
| BankReconciliationPage | `/more/accounting/bank-reconciliation?account_id` | Reconciliation table |
| ExpenseListPage | `/more/expenses` | Search, category filter, add-expense sheet |
| ExpenseDetailPage | `/more/expenses/:id` | Expense record |

## Reports (under More, 6)

| Screen | Route | Notes |
|---|---|---|
| ReportsDashboardPage | `/more/reports` | Report hub |
| ReportPage(loans) | `/more/reports/loans` | Summary + paginated rows |
| ReportPage(collections) | `/more/reports/collections` | " |
| ReportPage(investors) | `/more/reports/investors` | " |
| ReportPage(financial) | `/more/reports/financial` | " |
| ReportPage(profitability) | `/more/reports/profitability` | " |

## More + Settings (10)

| Screen | Route | Notes |
|---|---|---|
| MorePage | `/more` | Module index (role-filtered) |
| NotificationsPage | `/more/notifications` | In-app notifications + mark-read |
| SettingsPage | `/more/settings` | Settings hub |
| OrganizationSettingsPage | `/more/settings/organization` | Org profile |
| BranchManagementPage | `/more/settings/branches` | Branch list |
| UserManagementPage | `/more/settings/users` | Users + roles |
| RolePermissionPage | `/more/settings/roles` | Role → permissions matrix |
| ConfigPage ×4 | `/more/settings/{loan,interest,penalty,discount}-config` | LoanConfigurationPage, InterestConfigurationPage, PenaltyConfigurationPage, DiscountConfigurationPage subclasses |
| SubscriptionPage | `/more/settings/subscription` | Plan details |
| SecuritySettingsPage | `/more/settings/security` | Change password |

**Total: ~62 dedicated screens** across 9 modules (§B4 coverage).
