import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/utils/list_query.dart';
import '../../../core/utils/paginated.dart';
import '../../../shared/models/borrower.dart';
import '../../../shared/models/loan.dart';
import '../../../shared/models/payment.dart';
import '../data/borrower_repository.dart';

final borrowerQueryProvider =
    StateProvider.autoDispose<ListQuery>((ref) => const ListQuery());

final borrowerListProvider =
    FutureProvider.autoDispose<Paginated<Borrower>>((ref) {
  ref.watch(syncRevisionProvider);
  return ref
      .watch(borrowerRepositoryProvider)
      .list(ref.watch(borrowerQueryProvider));
});

final borrowerDetailProvider =
    FutureProvider.autoDispose.family<Borrower, int>((ref, id) {
  ref.watch(syncRevisionProvider);
  return ref.watch(borrowerRepositoryProvider).detail(id);
});

final borrowerDocumentsProvider =
    FutureProvider.autoDispose.family<List<BorrowerDocument>, int>((ref, id) {
  ref.watch(syncRevisionProvider);
  return ref.watch(borrowerRepositoryProvider).documents(id);
});

final borrowerLoansProvider =
    FutureProvider.autoDispose.family<Paginated<Loan>, int>((ref, id) {
  ref.watch(syncRevisionProvider);
  return ref.watch(borrowerRepositoryProvider).loans(id);
});

final borrowerPaymentsProvider =
    FutureProvider.autoDispose.family<Paginated<Payment>, int>((ref, id) {
  ref.watch(syncRevisionProvider);
  return ref.watch(borrowerRepositoryProvider).payments(id);
});
