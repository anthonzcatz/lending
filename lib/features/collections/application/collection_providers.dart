import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/providers/app_providers.dart';
import 'package:lending_app/core/utils/list_query.dart';
import 'package:lending_app/core/utils/paginated.dart';
import 'package:lending_app/features/collections/data/collection_repository.dart';
import 'package:lending_app/shared/models/analytics.dart';
import 'package:lending_app/shared/models/payment.dart';
import 'package:lending_app/shared/models/promise_to_pay.dart';

final collectionQueryProvider =
    StateProvider.autoDispose<ListQuery>((ref) => const ListQuery());

final overdueQueryProvider =
    StateProvider.autoDispose<ListQuery>((ref) => const ListQuery());

final paymentQueryProvider =
    StateProvider.autoDispose<ListQuery>((ref) => const ListQuery());

final promiseQueryProvider =
    StateProvider.autoDispose<ListQuery>((ref) => const ListQuery());

final collectionDashboardProvider =
    FutureProvider.autoDispose<DashboardData>((ref) {
  ref.watch(syncRevisionProvider);
  return ref.watch(collectionRepositoryProvider).dashboard();
});

final collectionDueProvider =
    FutureProvider.autoDispose<Paginated<Map<String, dynamic>>>((ref) {
  ref.watch(syncRevisionProvider);
  return ref
      .watch(collectionRepositoryProvider)
      .dueList(ref.watch(collectionQueryProvider));
});

final overdueListProvider =
    FutureProvider.autoDispose<Paginated<Map<String, dynamic>>>((ref) {
  ref.watch(syncRevisionProvider);
  return ref
      .watch(collectionRepositoryProvider)
      .overdue(ref.watch(overdueQueryProvider));
});

final paymentHistoryProvider =
    FutureProvider.autoDispose<Paginated<Payment>>((ref) {
  ref.watch(syncRevisionProvider);
  return ref
      .watch(collectionRepositoryProvider)
      .history(ref.watch(paymentQueryProvider));
});

final paymentDetailProvider =
    FutureProvider.autoDispose.family<Payment, int>((ref, id) {
  ref.watch(syncRevisionProvider);
  return ref.watch(collectionRepositoryProvider).payment(id);
});

final promiseListProvider =
    FutureProvider.autoDispose<Paginated<PromiseToPay>>((ref) {
  ref.watch(syncRevisionProvider);
  return ref
      .watch(collectionRepositoryProvider)
      .promises(ref.watch(promiseQueryProvider));
});
