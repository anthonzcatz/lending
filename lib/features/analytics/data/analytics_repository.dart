import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../shared/models/analytics.dart';
import '../../../shared/models/organization.dart';

final analyticsRepositoryProvider = Provider<AnalyticsRepository>(
  (ref) => AnalyticsRepository(ref),
);

class AnalyticsRepository {
  AnalyticsRepository(this._ref);
  final Ref _ref;

  /// GET /analytics/dashboard?from=&to=&branch_id=&loan_product_id=
  Future<DashboardData> dashboard({
    String? from,
    String? to,
    int? branchId,
    int? loanProductId,
  }) async {
    final res = await _ref.read(apiClientProvider).get(
      '/analytics/dashboard',
      query: {
        'from': ?from,
        'to': ?to,
        'branch_id': ?branchId,
        'loan_product_id': ?loanProductId,
      },
    );
    return DashboardData.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? res ?? const {}),
    );
  }

  /// Single chart series for a dedicated analytics page.
  Future<ChartSeries> chart(
    String key, {
    String? from,
    String? to,
    int? branchId,
  }) async {
    final res = await _ref.read(apiClientProvider).get(
      '/analytics/charts/$key',
      query: {
        'from': ?from,
        'to': ?to,
        'branch_id': ?branchId,
      },
    );
    return ChartSeries.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? res ?? const {}),
    );
  }

  Future<List<Branch>> branches() async {
    final res = await _ref.read(apiClientProvider).get('/branches');
    return ((res as Map?)?['data'] as List? ?? res as List? ?? const [])
        .map((e) => Branch.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
