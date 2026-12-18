import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/utils/list_query.dart';
import '../../../core/utils/paginated.dart';
import '../../../shared/models/loan.dart';
import '../../../shared/models/promise_to_pay.dart';

final loanRepositoryProvider = Provider<LoanRepository>(
  (ref) => LoanRepository(ref),
);

class LoanRepository {
  LoanRepository(this._ref);
  final Ref _ref;

  Future<Paginated<Loan>> list(ListQuery query) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/loans', query: query.toQuery());
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      Loan.fromJson,
    );
  }

  Future<Loan> detail(int id) async {
    final res = await _ref.read(apiClientProvider).get('/loans/$id');
    return Loan.fromJson(
      Map<String, dynamic>.from(
        (res as Map?)?['data'] as Map? ?? res ?? const {},
      ),
    );
  }

  Future<Paginated<LoanProduct>> products({
    int page = 1,
    bool includeInactive = false,
  }) async {
    final res = await _ref
        .read(apiClientProvider)
        .get(
          '/loan-products',
          query: {'page': page, if (includeInactive) 'include_inactive': 1},
        );
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      LoanProduct.fromJson,
    );
  }

  Future<LoanProduct> productDetail(int id) async {
    final res = await _ref.read(apiClientProvider).get('/loan-products/$id');
    return LoanProduct.fromJson(
      Map<String, dynamic>.from(
        (res as Map?)?['data'] as Map? ?? res ?? const {},
      ),
    );
  }

  Future<LoanProduct> createProduct(Map<String, dynamic> body) async {
    final res = await _ref
        .read(apiClientProvider)
        .post('/loan-products', body: body);
    return LoanProduct.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<LoanProduct> updateProduct(int id, Map<String, dynamic> body) async {
    final res = await _ref
        .read(apiClientProvider)
        .put('/loan-products/$id', body: body);
    return LoanProduct.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Loan> apply(Map<String, dynamic> body) async {
    final res = await _ref.read(apiClientProvider).post('/loans', body: body);
    return Loan.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Loan> approve(
    int id, {
    required DateTime disbursedAt,
    DateTime? firstPaymentDate,
  }) async {
    final res = await _ref
        .read(apiClientProvider)
        .post(
          '/loans/$id/approve',
          body: {
            'disbursed_at': _apiDate(disbursedAt),
            if (firstPaymentDate != null)
              'first_payment_date': _apiDate(firstPaymentDate),
          },
        );
    return Loan.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  String _apiDate(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Future<Loan> reject(int id, {String? reason}) async {
    final res = await _ref
        .read(apiClientProvider)
        .post('/loans/$id/reject', body: {'reason': reason});
    return Loan.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<List<LoanSchedule>> schedule(int id) async {
    final res = await _ref.read(apiClientProvider).get('/loans/$id/schedule');
    return ((res as Map?)?['data'] as List? ?? res as List? ?? const [])
        .map((e) => LoanSchedule.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Loan> settle(
    int id, {
    required double amount,
    String? method,
    String? idempotencyKey,
  }) async {
    final res = await _ref
        .read(apiClientProvider)
        .post(
          '/loans/$id/settle',
          body: {
            'amount': amount,
            'method': ?method,
            'idempotency_key': ?idempotencyKey,
          },
        );
    return Loan.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Loan> writeOff(int id, {required String reason}) async {
    final res = await _ref
        .read(apiClientProvider)
        .post('/loans/$id/write-off', body: {'reason': reason});
    return Loan.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<List<PromiseToPay>> promises(int loanId) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/loans/$loanId/promises');
    return ((res as Map?)?['data'] as List? ?? const [])
        .map((e) => PromiseToPay.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<PromiseToPay> createPromise(
    int loanId, {
    required DateTime promisedDate,
    double? amount,
    String? note,
  }) async {
    final res = await _ref
        .read(apiClientProvider)
        .post(
          '/loans/$loanId/promises',
          body: {
            'promised_date':
                '${promisedDate.year}-${promisedDate.month.toString().padLeft(2, '0')}-${promisedDate.day.toString().padLeft(2, '0')}',
            'amount': ?amount,
            if (note != null && note.isNotEmpty) 'note': note,
          },
        );
    return PromiseToPay.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Loan> restructure(int id, Map<String, dynamic> body) async {
    final res = await _ref
        .read(apiClientProvider)
        .post('/loans/$id/restructure', body: body);
    return Loan.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }
}
