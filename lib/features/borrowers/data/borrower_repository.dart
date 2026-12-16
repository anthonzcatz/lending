import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/utils/list_query.dart';
import '../../../core/utils/paginated.dart';
import '../../../shared/models/borrower.dart';
import '../../../shared/models/loan.dart';
import '../../../shared/models/payment.dart';

final borrowerRepositoryProvider = Provider<BorrowerRepository>(
  (ref) => BorrowerRepository(ref),
);

class BorrowerRepository {
  BorrowerRepository(this._ref);
  final Ref _ref;

  Future<Paginated<Borrower>> list(ListQuery query) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/borrowers', query: query.toQuery());
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      Borrower.fromJson,
    );
  }

  Future<Borrower> detail(int id) async {
    final res =
        await _ref.read(apiClientProvider).get('/borrowers/$id');
    return Borrower.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? res ?? const {}),
    );
  }

  Future<Borrower> create(Map<String, dynamic> body) async {
    final res =
        await _ref.read(apiClientProvider).post('/borrowers', body: body);
    return Borrower.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Borrower> update(int id, Map<String, dynamic> body) async {
    final res = await _ref
        .read(apiClientProvider)
        .put('/borrowers/$id', body: body);
    return Borrower.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<List<BorrowerDocument>> documents(int id) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/borrowers/$id/documents');
    return ((res as Map?)?['data'] as List? ?? res as List? ?? const [])
        .map((e) => BorrowerDocument.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<BorrowerDocument> uploadDocument(
    int borrowerId, {
    required List<int> bytes,
    required String filename,
    required String type,
  }) async {
    final res = await _ref.read(apiClientProvider).postMultipart(
      '/borrowers/$borrowerId/documents',
      bytes: bytes,
      filename: filename,
      fields: {'type': type},
    );
    return BorrowerDocument.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<List<int>> downloadDocumentBytes(int documentId) =>
      _ref.read(apiClientProvider).getBytes('/documents/$documentId/download');

  Future<Paginated<Loan>> loans(int id, {int page = 1}) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/borrowers/$id/loans', query: {'page': page});
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      Loan.fromJson,
    );
  }

  Future<Paginated<Payment>> payments(int id, {int page = 1}) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/borrowers/$id/payments', query: {'page': page});
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      Payment.fromJson,
    );
  }
}
