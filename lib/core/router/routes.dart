/// Canonical route names + paths (NAVIGATION_MAP.md documents these).
///
/// Primary branches (max five, §B3): home, loans, borrowers,
/// collections, more. Everything under /more/… is a dedicated route
/// pushed onto the More branch's stack.
abstract final class Routes {
  static const login = '/login';

  // Home branch
  static const home = '/home';
  static const financialOverview = '/home/financial-overview';
  static const collectionAnalytics = '/home/collection-analytics';
  static const portfolioAnalytics = '/home/portfolio-analytics';

  // Loans branch
  static const loans = '/loans';
  static const loanApply = '/loans/apply';
  static const loanProducts = '/loans/products';
  static const loanProductCreate = '/loans/products/new';
  static String loanDetail(int id) => '/loans/$id';
  static String loanProductDetail(int id) => '/loans/products/$id';
  static String loanProductEdit(int id) => '/loans/products/$id/edit';
  static String loanApproval(int id) => '/loans/$id/approval';
  static String loanSchedule(int id) => '/loans/$id/schedule';
  static String loanSettlement(int id) => '/loans/$id/settlement';
  static String loanRestructure(int id) => '/loans/$id/restructure';

  // Borrowers branch
  static const borrowers = '/borrowers';
  static const borrowerCreate = '/borrowers/new';
  static String borrowerDetail(int id) => '/borrowers/$id';
  static String borrowerEdit(int id) => '/borrowers/$id/edit';
  static String borrowerDocuments(int id) => '/borrowers/$id/documents';
  static String borrowerLoans(int id) => '/borrowers/$id/loans';
  static String borrowerPayments(int id) => '/borrowers/$id/payments';

  // Collections branch
  static const collections = '/collections';
  static const collectionList = '/collections/list';
  static const recordPayment = '/collections/record-payment';
  static String recordPaymentForLoan(int loanId) =>
      '$recordPayment?loan=$loanId';
  static const paymentAllocation = '/collections/payment-allocation';
  static const paymentHistory = '/collections/payments';
  static const overdueAccounts = '/collections/overdue';
  static const promiseList = '/collections/promises';
  static String collectionDetail(int id) => '/collections/$id';
  static String paymentReceipt(int id) => '/collections/payments/$id/receipt';
  static String paymentReversal(int id) => '/collections/payments/$id/reversal';

  // More branch
  static const more = '/more';
  static const investors = '/more/investors';
  static String investorDetail(int id) => '/more/investors/$id';
  static String investorContribution(int id) =>
      '/more/investors/$id/contribution';
  static String investorWithdrawal(int id) => '/more/investors/$id/withdrawal';
  static String investorStatement(int id) => '/more/investors/$id/statement';
  static const profitSharing = '/more/profit-sharing';
  static const profitAllocation = '/more/profit-allocation';
  static const profitDistribution = '/more/profit-distribution';

  static const accounting = '/more/accounting';
  static const chartOfAccounts = '/more/accounting/chart-of-accounts';
  static const journalEntry = '/more/accounting/journal-entry';
  static const generalLedger = '/more/accounting/general-ledger';
  static const expenses = '/more/expenses';
  static String expenseDetail(int id) => '/more/expenses/$id';
  static const cashManagement = '/more/accounting/cash';
  static const bankAccounts = '/more/accounting/bank-accounts';
  static const bankReconciliation = '/more/accounting/bank-reconciliation';

  static const reports = '/more/reports';
  static const loanReports = '/more/reports/loans';
  static const collectionReports = '/more/reports/collections';
  static const investorReports = '/more/reports/investors';
  static const financialReports = '/more/reports/financial';
  static const profitabilityReports = '/more/reports/profitability';
  static const parReports = '/more/reports/par';

  static const notifications = '/more/notifications';
  static const auditLogs = '/more/audit-logs';

  static const settings = '/more/settings';
  static const organizationSettings = '/more/settings/organization';
  static const branchManagement = '/more/settings/branches';
  static const userManagement = '/more/settings/users';
  static const rolePermissions = '/more/settings/roles';
  static const loanConfiguration = '/more/settings/loan-config';
  static const interestConfiguration = '/more/settings/interest-config';
  static const penaltyConfiguration = '/more/settings/penalty-config';
  static const discountConfiguration = '/more/settings/discount-config';
  static const subscription = '/more/settings/subscription';
  static const securitySettings = '/more/settings/security';
}
