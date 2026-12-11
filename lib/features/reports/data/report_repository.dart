import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/utils/paginated.dart';

final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => ReportRepository(ref),
);

/// Report rows are generic maps — each report type has its own columns.
class ReportRepository {
  ReportRepository(this._ref);
  final Ref _ref;

  /// GET /reports/{type} — type: loans | collections | investors |
  /// financial | profitability. Returns summary + paginated rows.
  Future<Map<String, dynamic>> run(
    String type, {
    String? from,
    String? to,
    int? branchId,
    int? loanProductId,
    int page = 1,
  }) async {
    final res = await _ref.read(apiClientProvider).get(
      '/reports/$type',
      query: {
        'from': ?from,
        'to': ?to,
        'branch_id': ?branchId,
        'loan_product_id': ?loanProductId,
        'page': page,
      },
    );
    return Map<String, dynamic>.from(
      (res as Map?)?['data'] as Map? ?? res ?? const {},
    );
  }

  Paginated<Map<String, dynamic>> rowsOf(Map<String, dynamic> payload) {
    final rows = payload['rows'];
    if (rows is Map<String, dynamic>) {
      return Paginated.fromJson(rows, (r) => r);
    }
    if (rows is List) {
      return Paginated(
        items: rows.cast<Map<String, dynamic>>(),
        page: 1,
        perPage: rows.length,
        total: rows.length,
        lastPage: 1,
      );
    }
    return const Paginated.empty();
  }

  List<Map<String, dynamic>> summaryOf(Map<String, dynamic> payload) {
    final summary = payload['summary'];
    if (summary is Map) {
      return summary.entries
          .map((e) => {
                'label': e.key.toString(),
                'value': e.value,
              })
          .toList();
    }
    return const [];
  }
}
