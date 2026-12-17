import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/utils/list_query.dart';
import '../../../core/utils/paginated.dart';
import '../../../shared/models/analytics.dart';
import '../../../shared/models/payment.dart';
import '../../../shared/models/promise_to_pay.dart';

final collectionRepositoryProvider = Provider<CollectionRepository>(
  (ref) => CollectionRepository(ref),
);

class CollectionRepository {
  CollectionRepository(this._ref);
  final Ref _ref;

  /// Collection dashboard: due today, collected, overdue buckets.
  Future<DashboardData> dashboard() async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/collections/dashboard');
    return DashboardData.fromJson(
      Map<String, dynamic>.from(
        (res as Map?)?['data'] as Map? ?? res ?? const {},
      ),
    );
  }

  /// Accounts due for collection (schedule-level rows).
  Future<Paginated<Map<String, dynamic>>> dueList(ListQuery query) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/collections/due', query: query.toQuery());
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      (row) => row,
    );
  }

  Future<Paginated<Map<String, dynamic>>> overdue(ListQuery query) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/collections/overdue', query: query.toQuery());
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      (row) => row,
    );
  }

  /// Promise-to-pay worklist with status/due filters.
  Future<Paginated<PromiseToPay>> promises(ListQuery query) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/collections/promises', query: query.toQuery());
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      PromiseToPay.fromJson,
    );
  }

  Future<Paginated<Payment>> history(ListQuery query) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/payments', query: query.toQuery());
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      Payment.fromJson,
    );
  }

  Future<Payment> payment(int id) async {
    final res = await _ref.read(apiClientProvider).get('/payments/$id');
    return Payment.fromJson(
      Map<String, dynamic>.from(
        (res as Map?)?['data'] as Map? ?? res ?? const {},
      ),
    );
  }

  /// Server-side preview: amount → penalty/interest/principal/excess.
  Future<PaymentAllocationPreview> previewAllocation({
    required int loanId,
    required double amount,
    List<SchedulePaymentAllocation>? scheduleAllocations,
  }) async {
    final res = await _ref
        .read(apiClientProvider)
        .post(
          '/payments/preview',
          body: {
            'loan_id': loanId,
            'amount': amount,
            if (scheduleAllocations != null && scheduleAllocations.isNotEmpty)
              'schedule_allocations': scheduleAllocations
                  .map((allocation) => allocation.toJson())
                  .toList(),
          },
        );
    return PaymentAllocationPreview.fromJson(
      Map<String, dynamic>.from(
        (res as Map?)?['data'] as Map? ?? res ?? const {},
      ),
    );
  }

  /// Post a payment — server runs it inside a transaction.
  Future<Payment> record(Map<String, dynamic> body) async {
    final res = await _ref
        .read(apiClientProvider)
        .post('/payments', body: body);
    return Payment.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Payment> reverse(int id, {required String reason}) async {
    final res = await _ref
        .read(apiClientProvider)
        .post('/payments/$id/reverse', body: {'reason': reason});
    return Payment.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }
}
