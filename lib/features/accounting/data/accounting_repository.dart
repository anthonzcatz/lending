import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/utils/list_query.dart';
import '../../../core/utils/paginated.dart';
import '../../../shared/models/accounting.dart';

final accountingRepositoryProvider = Provider<AccountingRepository>(
  (ref) => AccountingRepository(ref),
);

class AccountingRepository {
  AccountingRepository(this._ref);
  final Ref _ref;

  Future<List<Account>> chartOfAccounts() async {
    final res =
        await _ref.read(apiClientProvider).get('/accounting/accounts');
    return ((res as Map?)?['data'] as List? ?? res as List? ?? const [])
        .map((e) => Account.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Paginated<JournalEntry>> journalEntries(ListQuery query) async {
    final res = await _ref.read(apiClientProvider).get(
      '/accounting/journal-entries',
      query: query.toQuery(),
    );
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      JournalEntry.fromJson,
    );
  }

  Future<JournalEntry> postJournalEntry(Map<String, dynamic> body) async {
    final res = await _ref.read(apiClientProvider).post(
      '/accounting/journal-entries',
      body: body,
    );
    return JournalEntry.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  /// General ledger lines for one account.
  Future<Paginated<Map<String, dynamic>>> ledger(
    int accountId, {
    int page = 1,
    String? from,
    String? to,
  }) async {
    final res = await _ref.read(apiClientProvider).get(
      '/accounting/accounts/$accountId/ledger',
      query: {
        'page': page,
        'from': ?from,
        'to': ?to,
      },
    );
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      (row) => row,
    );
  }

  Future<Paginated<Expense>> expenses(ListQuery query) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/expenses', query: query.toQuery());
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      Expense.fromJson,
    );
  }

  Future<Expense> expenseDetail(int id) async {
    final res = await _ref.read(apiClientProvider).get('/expenses/$id');
    return Expense.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? res ?? const {}),
    );
  }

  Future<Expense> createExpense(Map<String, dynamic> body) async {
    final res =
        await _ref.read(apiClientProvider).post('/expenses', body: body);
    return Expense.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Expense> voidExpense(int id, String reason) async {
    final res = await _ref
        .read(apiClientProvider)
        .post('/expenses/$id/void', body: {'reason': reason});
    return Expense.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<List<BankAccount>> bankAccounts() async {
    final res =
        await _ref.read(apiClientProvider).get('/accounting/bank-accounts');
    return ((res as Map?)?['data'] as List? ?? res as List? ?? const [])
        .map((e) => BankAccount.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<BankAccount> createBankAccount(Map<String, dynamic> body) async {
    final res = await _ref
        .read(apiClientProvider)
        .post('/accounting/bank-accounts', body: body);
    return BankAccount.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<BankAccount> updateBankAccount(
      int id, Map<String, dynamic> body) async {
    final res = await _ref
        .read(apiClientProvider)
        .put('/accounting/bank-accounts/$id', body: body);
    return BankAccount.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Map<String, dynamic>> cashPosition() async {
    final res =
        await _ref.read(apiClientProvider).get('/accounting/cash-position');
    return Map<String, dynamic>.from(
      (res as Map?)?['data'] as Map? ?? res ?? const {},
    );
  }

  Future<Paginated<Map<String, dynamic>>> reconciliation(
    int bankAccountId, {
    int page = 1,
  }) async {
    final res = await _ref.read(apiClientProvider).get(
      '/accounting/bank-accounts/$bankAccountId/reconciliation',
      query: {'page': page},
    );
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      (row) => row,
    );
  }
  Future<void> reconcilePayment(int bankAccountId, int paymentId) async {
    await _ref.read(apiClientProvider).post(
      '/accounting/bank-accounts/$bankAccountId/reconciliation/$paymentId',
    );
  }

}
