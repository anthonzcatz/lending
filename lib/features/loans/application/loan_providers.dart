import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lending_app/core/utils/list_query.dart';
import 'package:lending_app/core/utils/paginated.dart';
import 'package:lending_app/features/loans/data/loan_repository.dart';
import 'package:lending_app/shared/models/loan.dart';
import 'package:lending_app/shared/models/promise_to_pay.dart';

final loanQueryProvider =
    StateProvider.autoDispose<ListQuery>((ref) => const ListQuery());

final loanListProvider =
    FutureProvider.autoDispose<Paginated<Loan>>((ref) {
  return ref
      .watch(loanRepositoryProvider)
      .list(ref.watch(loanQueryProvider));
});

final loanDetailProvider =
    FutureProvider.autoDispose.family<Loan, int>((ref, id) {
  return ref.watch(loanRepositoryProvider).detail(id);
});

final loanScheduleProvider =
    FutureProvider.autoDispose.family<List<LoanSchedule>, int>((ref, id) {
  return ref.watch(loanRepositoryProvider).schedule(id);
});

final loanPromisesProvider =
    FutureProvider.autoDispose.family<List<PromiseToPay>, int>((ref, id) {
  return ref.watch(loanRepositoryProvider).promises(id);
});

/// Current page of the loan-product catalog (drives [loanProductsProvider]).
final loanProductPageProvider = StateProvider.autoDispose<int>((ref) => 1);

final loanProductsProvider = FutureProvider<Paginated<LoanProduct>>((ref) {
  return ref
      .watch(loanRepositoryProvider)
      .products(page: ref.watch(loanProductPageProvider));
});

final loanProductDetailProvider =
    FutureProvider.autoDispose.family<LoanProduct, int>((ref, id) {
  return ref.watch(loanRepositoryProvider).productDetail(id);
});
