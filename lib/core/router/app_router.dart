import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/accounting/presentation/accounting_dashboard_page.dart';
import '../../features/accounting/presentation/bank_accounts_page.dart';
import '../../features/accounting/presentation/bank_reconciliation_page.dart';
import '../../features/accounting/presentation/cash_management_page.dart';
import '../../features/accounting/presentation/chart_of_accounts_page.dart';
import '../../features/accounting/presentation/expense_detail_page.dart';
import '../../features/accounting/presentation/expense_list_page.dart';
import '../../features/accounting/presentation/general_ledger_page.dart';
import '../../features/accounting/presentation/journal_entry_page.dart';
import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/borrowers/presentation/borrower_detail_page.dart';
import '../../features/borrowers/presentation/borrower_documents_page.dart';
import '../../features/borrowers/presentation/borrower_form_page.dart';
import '../../features/borrowers/presentation/borrower_list_page.dart';
import '../../features/borrowers/presentation/borrower_loans_page.dart';
import '../../features/borrowers/presentation/borrower_payment_history_page.dart';
import '../../features/collections/presentation/collection_dashboard_page.dart';
import '../../features/collections/presentation/collection_detail_page.dart';
import '../../features/collections/presentation/collection_list_page.dart';
import '../../features/collections/presentation/overdue_accounts_page.dart';
import '../../features/collections/presentation/promise_list_page.dart';
import '../../features/collections/presentation/payment_allocation_page.dart';
import '../../features/collections/presentation/payment_history_page.dart';
import '../../features/collections/presentation/payment_receipt_page.dart';
import '../../features/collections/presentation/payment_reversal_page.dart';
import '../../features/collections/presentation/record_payment_page.dart';
import '../../features/dashboard/presentation/collection_analytics_page.dart';
import '../../features/dashboard/presentation/financial_overview_page.dart';
import '../../features/dashboard/presentation/home_dashboard_page.dart';
import '../../features/dashboard/presentation/portfolio_analytics_page.dart';
import '../../features/investors/presentation/capital_transaction_page.dart';
import '../../features/investors/presentation/investor_detail_page.dart';
import '../../features/investors/presentation/investor_list_page.dart';
import '../../features/investors/presentation/investor_statement_page.dart';
import '../../features/investors/presentation/profit_allocation_page.dart';
import '../../features/investors/presentation/profit_distribution_page.dart';
import '../../features/investors/presentation/profit_sharing_page.dart';
import '../../features/loans/presentation/loan_application_page.dart';
import '../../features/loans/presentation/loan_approval_page.dart';
import '../../features/loans/presentation/loan_detail_page.dart';
import '../../features/loans/presentation/loan_list_page.dart';
import '../../features/loans/presentation/loan_product_detail_page.dart';
import '../../features/loans/presentation/loan_product_form_page.dart';
import '../../features/loans/presentation/loan_product_list_page.dart';
import '../../features/loans/presentation/loan_restructure_page.dart';
import '../../features/loans/presentation/loan_schedule_page.dart';
import '../../features/loans/presentation/loan_settlement_page.dart';
import '../../features/more/presentation/more_page.dart';
import '../../features/more/presentation/audit_logs_page.dart';
import '../../features/more/presentation/notifications_page.dart';
import '../../features/reports/presentation/report_page.dart';
import '../../features/reports/presentation/par_report_page.dart';
import '../../features/reports/presentation/reports_dashboard_page.dart';
import '../../features/settings/presentation/branch_management_page.dart';
import '../../features/settings/presentation/config_page.dart';
import '../../features/settings/presentation/organization_settings_page.dart';
import '../../features/settings/presentation/role_permission_page.dart';
import '../../features/settings/presentation/security_settings_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/settings/presentation/subscription_page.dart';
import '../../features/settings/presentation/user_management_page.dart';
import '../../shared/models/payment.dart';
import '../widgets/not_found_page.dart';
import 'app_shell.dart';
import 'routes.dart';

/// Route prefixes restricted to manager/admin roles — collectors are
/// bounced back to Home (§B3 role guards).
const _permissionPrefixes = {
  '/home/financial-overview': 'reports.view',
  '/home/portfolio-analytics': 'reports.view',
  '/home/collection-analytics': 'collections.view',
  '/loans/apply': 'loans.create',
  '/borrowers/new': 'borrowers.create',
  '/collections/record-payment': 'payments.record',
  '/more/investors': 'investors.view',
  '/more/profit-': 'investors.view',
  '/more/accounting': 'accounting.view',
  '/more/expenses': 'expenses.view',
  '/more/reports': 'reports.view',
  '/more/audit-logs': 'audit.view',
  '/more/settings': 'settings.manage',
};

String? _requiredPermissionFor(String path) {
  for (final entry in _permissionPrefixes.entries) {
    if (path.startsWith(entry.key)) return entry.value;
  }
  if (RegExp(r'^/loans/\d+/approval$').hasMatch(path)) {
    return 'loans.approve';
  }
  if (RegExp(r'^/loans/\d+/settlement$').hasMatch(path)) {
    return 'loans.settle';
  }
  if (RegExp(r'^/loans/\d+/restructure$').hasMatch(path)) {
    return 'loans.restructure';
  }
  if (RegExp(r'^/borrowers/\d+/edit$').hasMatch(path)) {
    return 'borrowers.edit';
  }
  if (RegExp(r'^/collections/payments/\d+/reversal$').hasMatch(path)) {
    return 'payments.reverse';
  }
  return null;
}

bool _requiresCentralAccess(String path) {
  if (path.startsWith('/more/investors') ||
      path.startsWith('/more/profit-') ||
      path.startsWith('/more/accounting') ||
      path.startsWith('/more/audit-logs')) {
    return true;
  }
  if (path == Routes.organizationSettings ||
      path == Routes.branchManagement ||
      path == Routes.penaltyConfiguration ||
      path == Routes.subscription) {
    return true;
  }
  return path == Routes.loanProductCreate ||
      RegExp(r'^/loans/products/\d+/edit$').hasMatch(path);
}

int _id(GoRouterState state) =>
    int.tryParse(state.pathParameters['id'] ?? '') ?? 0;

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.onDispose(refresh.dispose);
  ref.listen(authControllerProvider, (_, _) => refresh.value++);

  final router = GoRouter(
    initialLocation: Routes.home,
    refreshListenable: refresh,
    errorBuilder: (context, state) =>
        NotFoundPage(location: state.uri.toString()),
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final path = state.uri.path;
      final onLogin = path == Routes.login;

      switch (auth.status) {
        case AuthStatus.unknown:
          return onLogin ? null : Routes.login;
        case AuthStatus.unauthenticated:
          return onLogin ? null : Routes.login;
        case AuthStatus.authenticated:
          if (onLogin) return Routes.home;
          final user = auth.user;
          // Temp passwords (seeded accounts, admin resets, new users)
          // must be replaced before the app is usable — any navigation
          // elsewhere bounces back to the security settings page.
          if (user != null &&
              user.mustChangePassword &&
              path != Routes.securitySettings) {
            return Routes.securitySettings;
          }
          // Managing your own password is role-agnostic, so the security
          // page stays reachable for collectors even though the rest of
          // settings is manager-only.
          final requiredPermission = _requiredPermissionFor(path);
          if (user != null &&
              path != Routes.securitySettings &&
              requiredPermission != null &&
              !user.can(requiredPermission)) {
            return Routes.home;
          }
          if (user != null &&
              !user.hasCentralAccess &&
              _requiresCentralAccess(path)) {
            return Routes.home;
          }
          return null;
      }
    },
    routes: [
      GoRoute(
        path: Routes.login,
        builder: (context, state) => const LoginPage(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          // ── Home ────────────────────────────────────────────────
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.home,
                builder: (context, state) => const HomeDashboardPage(),
                routes: [
                  GoRoute(
                    path: 'financial-overview',
                    builder: (context, state) => const FinancialOverviewPage(),
                  ),
                  GoRoute(
                    path: 'collection-analytics',
                    builder: (context, state) =>
                        const CollectionAnalyticsPage(),
                  ),
                  GoRoute(
                    path: 'portfolio-analytics',
                    builder: (context, state) => const PortfolioAnalyticsPage(),
                  ),
                ],
              ),
            ],
          ),
          // ── Loans ───────────────────────────────────────────────
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.loans,
                builder: (context, state) => const LoanListPage(),
                routes: [
                  GoRoute(
                    path: 'apply',
                    builder: (context, state) => LoanApplicationPage(
                      borrowerId: int.tryParse(
                        state.uri.queryParameters['borrower'] ?? '',
                      ),
                      productId: int.tryParse(
                        state.uri.queryParameters['product'] ?? '',
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'products',
                    builder: (context, state) => const LoanProductListPage(),
                  ),
                  GoRoute(
                    path: 'products/new',
                    builder: (context, state) => const LoanProductFormPage(),
                  ),
                  GoRoute(
                    path: 'products/:id',
                    builder: (context, state) =>
                        LoanProductDetailPage(productId: _id(state)),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        builder: (context, state) =>
                            LoanProductFormPage(productId: _id(state)),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: ':id',
                    builder: (context, state) =>
                        LoanDetailPage(loanId: _id(state)),
                    routes: [
                      GoRoute(
                        path: 'approval',
                        builder: (context, state) =>
                            LoanApprovalPage(loanId: _id(state)),
                      ),
                      GoRoute(
                        path: 'schedule',
                        builder: (context, state) =>
                            LoanSchedulePage(loanId: _id(state)),
                      ),
                      GoRoute(
                        path: 'settlement',
                        builder: (context, state) =>
                            LoanSettlementPage(loanId: _id(state)),
                      ),
                      GoRoute(
                        path: 'restructure',
                        builder: (context, state) =>
                            LoanRestructurePage(loanId: _id(state)),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          // ── Borrowers ───────────────────────────────────────────
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.borrowers,
                builder: (context, state) => const BorrowerListPage(),
                routes: [
                  GoRoute(
                    path: 'new',
                    builder: (context, state) => const BorrowerFormPage(),
                  ),
                  GoRoute(
                    path: ':id',
                    builder: (context, state) =>
                        BorrowerDetailPage(borrowerId: _id(state)),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        builder: (context, state) =>
                            BorrowerFormPage(borrowerId: _id(state)),
                      ),
                      GoRoute(
                        path: 'documents',
                        builder: (context, state) =>
                            BorrowerDocumentsPage(borrowerId: _id(state)),
                      ),
                      GoRoute(
                        path: 'loans',
                        builder: (context, state) =>
                            BorrowerLoansPage(borrowerId: _id(state)),
                      ),
                      GoRoute(
                        path: 'payments',
                        builder: (context, state) =>
                            BorrowerPaymentHistoryPage(borrowerId: _id(state)),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          // ── Collections ─────────────────────────────────────────
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.collections,
                builder: (context, state) => const CollectionDashboardPage(),
                routes: [
                  GoRoute(
                    path: 'list',
                    builder: (context, state) => const CollectionListPage(),
                  ),
                  GoRoute(
                    path: 'record-payment',
                    builder: (context, state) {
                      final extra = state.extra;
                      final allocations =
                          extra is List<SchedulePaymentAllocation>
                          ? extra
                          : const <SchedulePaymentAllocation>[];

                      return RecordPaymentPage(
                        loanId: int.tryParse(
                          state.uri.queryParameters['loan'] ?? '',
                        ),
                        initialScheduleAllocations: allocations,
                      );
                    },
                  ),
                  GoRoute(
                    path: 'payment-allocation',
                    builder: (context, state) => PaymentAllocationPage(
                      loanId:
                          int.tryParse(
                            state.uri.queryParameters['loan_id'] ?? '',
                          ) ??
                          0,
                      amount:
                          double.tryParse(
                            state.uri.queryParameters['amount'] ?? '',
                          ) ??
                          0,
                    ),
                  ),
                  GoRoute(
                    path: 'payments',
                    builder: (context, state) => const PaymentHistoryPage(),
                    routes: [
                      GoRoute(
                        path: ':id/receipt',
                        builder: (context, state) =>
                            PaymentReceiptPage(paymentId: _id(state)),
                      ),
                      GoRoute(
                        path: ':id/reversal',
                        builder: (context, state) =>
                            PaymentReversalPage(paymentId: _id(state)),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'overdue',
                    builder: (context, state) => const OverdueAccountsPage(),
                  ),
                  GoRoute(
                    path: 'promises',
                    builder: (context, state) => const PromiseListPage(),
                  ),
                  GoRoute(
                    path: ':id',
                    builder: (context, state) =>
                        CollectionDetailPage(loanId: _id(state)),
                  ),
                ],
              ),
            ],
          ),
          // ── More ────────────────────────────────────────────────
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.more,
                builder: (context, state) => const MorePage(),
                routes: [
                  // Investors + profit sharing
                  GoRoute(
                    path: 'investors',
                    builder: (context, state) => const InvestorListPage(),
                    routes: [
                      GoRoute(
                        path: ':id',
                        builder: (context, state) =>
                            InvestorDetailPage(investorId: _id(state)),
                        routes: [
                          GoRoute(
                            path: 'contribution',
                            builder: (context, state) => CapitalTransactionPage(
                              investorId: _id(state),
                              isContribution: true,
                            ),
                          ),
                          GoRoute(
                            path: 'withdrawal',
                            builder: (context, state) => CapitalTransactionPage(
                              investorId: _id(state),
                              isContribution: false,
                            ),
                          ),
                          GoRoute(
                            path: 'statement',
                            builder: (context, state) =>
                                InvestorStatementPage(investorId: _id(state)),
                          ),
                        ],
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'profit-sharing',
                    builder: (context, state) => const ProfitSharingPage(),
                  ),
                  GoRoute(
                    path: 'profit-allocation',
                    builder: (context, state) => const ProfitAllocationPage(),
                  ),
                  GoRoute(
                    path: 'profit-distribution',
                    builder: (context, state) => const ProfitDistributionPage(),
                  ),
                  // Accounting
                  GoRoute(
                    path: 'accounting',
                    builder: (context, state) =>
                        const AccountingDashboardPage(),
                    routes: [
                      GoRoute(
                        path: 'chart-of-accounts',
                        builder: (context, state) =>
                            const ChartOfAccountsPage(),
                      ),
                      GoRoute(
                        path: 'journal-entry',
                        builder: (context, state) => const JournalEntryPage(),
                      ),
                      GoRoute(
                        path: 'general-ledger',
                        builder: (context, state) => GeneralLedgerPage(
                          accountId: int.tryParse(
                            state.uri.queryParameters['account_id'] ?? '',
                          ),
                        ),
                      ),
                      GoRoute(
                        path: 'cash',
                        builder: (context, state) => const CashManagementPage(),
                      ),
                      GoRoute(
                        path: 'bank-accounts',
                        builder: (context, state) => const BankAccountsPage(),
                      ),
                      GoRoute(
                        path: 'bank-reconciliation',
                        builder: (context, state) => BankReconciliationPage(
                          accountId: int.tryParse(
                            state.uri.queryParameters['account_id'] ?? '',
                          ),
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'expenses',
                    builder: (context, state) => const ExpenseListPage(),
                    routes: [
                      GoRoute(
                        path: ':id',
                        builder: (context, state) =>
                            ExpenseDetailPage(expenseId: _id(state)),
                      ),
                    ],
                  ),
                  // Reports
                  GoRoute(
                    path: 'reports',
                    builder: (context, state) => const ReportsDashboardPage(),
                    routes: [
                      GoRoute(
                        path: 'loans',
                        builder: (context, state) => const ReportPage(
                          type: 'loans',
                          title: 'Loan reports',
                        ),
                      ),
                      GoRoute(
                        path: 'collections',
                        builder: (context, state) => const ReportPage(
                          type: 'collections',
                          title: 'Collection reports',
                        ),
                      ),
                      GoRoute(
                        path: 'investors',
                        builder: (context, state) => const ReportPage(
                          type: 'investors',
                          title: 'Investor reports',
                        ),
                      ),
                      GoRoute(
                        path: 'financial',
                        builder: (context, state) => const ReportPage(
                          type: 'financial',
                          title: 'Financial reports',
                        ),
                      ),
                      GoRoute(
                        path: 'profitability',
                        builder: (context, state) => const ReportPage(
                          type: 'profitability',
                          title: 'Profitability reports',
                        ),
                      ),
                      GoRoute(
                        path: 'par',
                        builder: (context, state) => const ParReportPage(),
                      ),
                    ],
                  ),
                  // Notifications + settings
                  GoRoute(
                    path: 'notifications',
                    builder: (context, state) => const NotificationsPage(),
                  ),
                  GoRoute(
                    path: 'audit-logs',
                    builder: (context, state) => const AuditLogsPage(),
                  ),
                  GoRoute(
                    path: 'settings',
                    builder: (context, state) => const SettingsPage(),
                    routes: [
                      GoRoute(
                        path: 'organization',
                        builder: (context, state) =>
                            const OrganizationSettingsPage(),
                      ),
                      GoRoute(
                        path: 'branches',
                        builder: (context, state) =>
                            const BranchManagementPage(),
                      ),
                      GoRoute(
                        path: 'users',
                        builder: (context, state) => const UserManagementPage(),
                      ),
                      GoRoute(
                        path: 'roles',
                        builder: (context, state) => const RolePermissionPage(),
                      ),
                      GoRoute(
                        path: 'penalty-config',
                        builder: (context, state) =>
                            const PenaltyConfigurationPage(),
                      ),
                      GoRoute(
                        path: 'subscription',
                        builder: (context, state) => const SubscriptionPage(),
                      ),
                      GoRoute(
                        path: 'security',
                        builder: (context, state) =>
                            const SecuritySettingsPage(),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
