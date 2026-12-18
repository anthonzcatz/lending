import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/app_providers.dart';
import '../../../shared/models/analytics.dart';
import '../../../shared/models/organization.dart';
import '../../analytics/data/analytics_repository.dart';

/// Dashboard filter state — date range + optional branch/product scope.
class DashboardFilter {
  const DashboardFilter({this.from, this.to, this.branchId, this.productId});

  factory DashboardFilter.lastDays(int days) {
    final now = DateTime.now();
    return DashboardFilter(
      from: DateTime(now.year, now.month, now.day - days),
      to: now,
    );
  }

  final DateTime? from;
  final DateTime? to;
  final int? branchId;
  final int? productId;

  String? get fromIso =>
      from == null ? null : DateFormat('yyyy-MM-dd').format(from!);
  String? get toIso =>
      to == null ? null : DateFormat('yyyy-MM-dd').format(to!);

  DashboardFilter copyWith({
    DateTime? Function()? from,
    DateTime? Function()? to,
    int? Function()? branchId,
    int? Function()? productId,
  }) =>
      DashboardFilter(
        from: from != null ? from() : this.from,
        to: to != null ? to() : this.to,
        branchId: branchId != null ? branchId() : this.branchId,
        productId: productId != null ? productId() : this.productId,
      );
}

final dashboardFilterProvider =
    StateProvider.autoDispose<DashboardFilter>((ref) {
  return DashboardFilter.lastDays(30);
});

final dashboardDataProvider =
    FutureProvider.autoDispose<DashboardData>((ref) {
  ref.watch(syncRevisionProvider);
  final filter = ref.watch(dashboardFilterProvider);
  return ref.watch(analyticsRepositoryProvider).dashboard(
        from: filter.fromIso,
        to: filter.toIso,
        branchId: filter.branchId,
        loanProductId: filter.productId,
      );
});

final dashboardBranchesProvider =
    FutureProvider.autoDispose<List<Branch>>((ref) {
  return ref.watch(analyticsRepositoryProvider).branches();
});
