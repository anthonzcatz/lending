import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/utils/list_query.dart';
import '../../../core/utils/paginated.dart';
import '../../../shared/models/loan.dart';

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
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? res ?? const {}),
    );
  }

  Future<Paginated<LoanProduct>> products({int page = 1}) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/loan-products', query: {'page': page});
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      LoanProduct.fromJson,
    );
  }

  Future<LoanProduct> productDetail(int id) async {
    final res = await _ref.read(apiClientProvider).get('/loan-products/$id');
    return LoanProduct.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? res ?? const {}),
    );
  }

  Future<Loan> apply(Map<String, dynamic> body) async {
    final res = await _ref
        .read(apiClientProvider)
        .post('/loans', body: body);
    return Loan.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Loan> approve(int id) async {
    final res =
        await _ref.read(apiClientProvider).post('/loans/$id/approve');
    return Loan.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Loan> reject(int id, {String? reason}) async {
    final res = await _ref
        .read(apiClientProvider)
        .post('/loans/$id/reject', body: {'reason': reason});
    return Loan.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<List<LoanSchedule>> schedule(int id) async {
    final res =
        await _ref.read(apiClientProvider).get('/loans/$id/schedule');
    return ((res as Map?)?['data'] as List? ?? res as List? ?? const [])
        .map((e) => LoanSchedule.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Loan> settle(int id, {required double amount, String? method}) async {
    final res = await _ref.read(apiClientProvider).post(
      '/loans/$id/settle',
      body: {'amount': amount, 'method': ?method},
    );
    return Loan.fromJson(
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
