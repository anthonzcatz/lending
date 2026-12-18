import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/providers/app_providers.dart';
import 'package:lending_app/core/utils/list_query.dart';
import 'package:lending_app/core/utils/paginated.dart';
import 'package:lending_app/features/accounting/data/accounting_repository.dart';
import 'package:lending_app/shared/models/accounting.dart';

final expenseQueryProvider = StateProvider.autoDispose<ListQuery>(
  (ref) => const ListQuery(),
);

final expenseListProvider = FutureProvider.autoDispose<Paginated<Expense>>((
  ref,
) {
  ref.watch(syncRevisionProvider);
  return ref
      .watch(accountingRepositoryProvider)
      .expenses(ref.watch(expenseQueryProvider));
});

final expenseDetailProvider = FutureProvider.autoDispose.family<Expense, int>((
  ref,
  id,
) {
  ref.watch(syncRevisionProvider);
  return ref.watch(accountingRepositoryProvider).expenseDetail(id);
});

final chartOfAccountsProvider = FutureProvider.autoDispose<List<Account>>((
  ref,
) {
  ref.watch(syncRevisionProvider);
  return ref.watch(accountingRepositoryProvider).chartOfAccounts();
});

final journalQueryProvider = StateProvider.autoDispose<ListQuery>(
  (ref) => const ListQuery(),
);

final journalEntriesProvider =
    FutureProvider.autoDispose<Paginated<JournalEntry>>((ref) {
      ref.watch(syncRevisionProvider);
      return ref
          .watch(accountingRepositoryProvider)
          .journalEntries(ref.watch(journalQueryProvider));
    });

final bankAccountsProvider = FutureProvider.autoDispose<List<BankAccount>>((
  ref,
) {
  ref.watch(syncRevisionProvider);
  return ref.watch(accountingRepositoryProvider).bankAccounts();
});

final cashPositionProvider = FutureProvider.autoDispose<Map<String, dynamic>>((
  ref,
) {
  ref.watch(syncRevisionProvider);
  return ref.watch(accountingRepositoryProvider).cashPosition();
});

/// Current page within the general-ledger view.
final ledgerPageProvider = StateProvider.autoDispose<int>((ref) => 1);

/// General-ledger lines for one account.
final ledgerProvider = FutureProvider.autoDispose
    .family<Paginated<Map<String, dynamic>>, int>((ref, accountId) {
      ref.watch(syncRevisionProvider);
      return ref
          .watch(accountingRepositoryProvider)
          .ledger(accountId, page: ref.watch(ledgerPageProvider));
    });

/// Current page within the bank-reconciliation view.
final reconciliationPageProvider = StateProvider.autoDispose<int>((ref) => 1);

/// Bank-reconciliation lines for one bank account.
final reconciliationProvider = FutureProvider.autoDispose
    .family<Paginated<Map<String, dynamic>>, int>((ref, bankAccountId) {
      ref.watch(syncRevisionProvider);
      return ref
          .watch(accountingRepositoryProvider)
          .reconciliation(
            bankAccountId,
            page: ref.watch(reconciliationPageProvider),
          );
    });
