import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/providers/app_providers.dart';
import 'package:lending_app/core/utils/list_query.dart';
import 'package:lending_app/core/utils/paginated.dart';
import 'package:lending_app/features/investors/data/investor_repository.dart';
import 'package:lending_app/shared/models/investor.dart';

final investorQueryProvider = StateProvider.autoDispose<ListQuery>(
  (ref) => const ListQuery(),
);

final investorListProvider = FutureProvider.autoDispose<Paginated<Investor>>((
  ref,
) {
  ref.watch(syncRevisionProvider);
  return ref
      .watch(investorRepositoryProvider)
      .list(ref.watch(investorQueryProvider));
});

final investorDetailProvider = FutureProvider.autoDispose.family<Investor, int>(
  (ref, id) {
    ref.watch(syncRevisionProvider);
    return ref.watch(investorRepositoryProvider).detail(id);
  },
);

/// Current page within an investor's capital-transaction history.
final capitalHistoryPageProvider = StateProvider.autoDispose<int>((ref) => 1);

final capitalHistoryProvider = FutureProvider.autoDispose
    .family<Paginated<CapitalTransaction>, int>((ref, investorId) {
      ref.watch(syncRevisionProvider);
      return ref
          .watch(investorRepositoryProvider)
          .capitalHistory(
            investorId,
            page: ref.watch(capitalHistoryPageProvider),
          );
    });

final distributionQueryProvider = StateProvider.autoDispose<ListQuery>(
  (ref) => const ListQuery(),
);

final distributionsProvider =
    FutureProvider.autoDispose<Paginated<ProfitDistribution>>((ref) {
      ref.watch(syncRevisionProvider);
      return ref
          .watch(investorRepositoryProvider)
          .distributions(ref.watch(distributionQueryProvider));
    });

/// Proposed profit allocation per investor for one 'YYYY-MM' period.
final allocationPreviewProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, period) {
      ref.watch(syncRevisionProvider);
      return ref
          .watch(investorRepositoryProvider)
          .allocationPreview(period: period);
    });

/// Investor statement (summary + lines) for a date range.
final investorStatementProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, ({int investorId, String? from, String? to})>(
      (ref, key) {
        ref.watch(syncRevisionProvider);
        return ref
            .watch(investorRepositoryProvider)
            .statement(key.investorId, from: key.from, to: key.to);
      },
    );
