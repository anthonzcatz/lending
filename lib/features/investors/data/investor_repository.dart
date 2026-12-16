import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/utils/list_query.dart';
import '../../../core/utils/paginated.dart';
import '../../../shared/models/investor.dart';

final investorRepositoryProvider = Provider<InvestorRepository>(
  (ref) => InvestorRepository(ref),
);

class InvestorRepository {
  InvestorRepository(this._ref);
  final Ref _ref;

  Future<Paginated<Investor>> list(ListQuery query) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/investors', query: query.toQuery());
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      Investor.fromJson,
    );
  }

  Future<Investor> createInvestor(Map<String, dynamic> body) async {
    final res =
        await _ref.read(apiClientProvider).post('/investors', body: body);
    return Investor.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Investor> updateInvestor(int id, Map<String, dynamic> body) async {
    final res = await _ref
        .read(apiClientProvider)
        .put('/investors/$id', body: body);
    return Investor.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Investor> detail(int id) async {
    final res = await _ref.read(apiClientProvider).get('/investors/$id');
    return Investor.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? res ?? const {}),
    );
  }

  Future<CapitalTransaction> transact(
    int investorId, {
    required String type,
    required double amount,
    String? notes,
  }) async {
    final res = await _ref.read(apiClientProvider).post(
      '/investors/$investorId/capital',
      body: {'type': type, 'amount': amount, 'notes': notes},
    );
    return CapitalTransaction.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Paginated<CapitalTransaction>> capitalHistory(
    int investorId, {
    int page = 1,
  }) async {
    final res = await _ref.read(apiClientProvider).get(
      '/investors/$investorId/capital',
      query: {'page': page},
    );
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      CapitalTransaction.fromJson,
    );
  }

  /// Investor statement (activity + totals) for a period.
  Future<Map<String, dynamic>> statement(
    int investorId, {
    String? from,
    String? to,
  }) async {
    final res = await _ref.read(apiClientProvider).get(
      '/investors/$investorId/statement',
      query: {'from': ?from, 'to': ?to},
    );
    return Map<String, dynamic>.from(
      (res as Map?)?['data'] as Map? ?? res ?? const {},
    );
  }

  Future<Paginated<ProfitDistribution>> distributions(ListQuery query) async {
    final res = await _ref.read(apiClientProvider).get(
      '/profit-distributions',
      query: query.toQuery(),
    );
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      ProfitDistribution.fromJson,
    );
  }

  /// Preview of proposed profit allocation per investor.
  Future<Map<String, dynamic>> allocationPreview({
    required String period,
  }) async {
    final res = await _ref.read(apiClientProvider).get(
      '/profit-distributions/preview',
      query: {'period': period},
    );
    return Map<String, dynamic>.from(
      (res as Map?)?['data'] as Map? ?? res ?? const {},
    );
  }

  Future<void> distribute({
    required String period,
    required double totalProfit,
  }) async {
    await _ref.read(apiClientProvider).post(
      '/profit-distributions',
      body: {'period': period, 'total_profit': totalProfit},
    );
  }
}
