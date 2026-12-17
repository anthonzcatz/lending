import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/utils/list_query.dart';
import '../../../core/utils/paginated.dart';
import '../../../shared/models/organization.dart';
import '../../../shared/models/user.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref),
);

class SettingsRepository {
  SettingsRepository(this._ref);
  final Ref _ref;

  Future<OrganizationSettings> organization() async {
    final res = await _ref.read(apiClientProvider).get('/settings/organization');
    return OrganizationSettings.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? res ?? const {}),
    );
  }

  Future<Branch> createBranch(String name, {bool isMain = false}) async {
    final res = await _ref.read(apiClientProvider).post(
      '/branches',
      body: {'name': name, 'is_main': isMain},
    );
    return Branch.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<Branch> updateBranch(
    int id, {
    String? name,
    bool? isMain,
  }) async {
    final res = await _ref.read(apiClientProvider).put(
      '/branches/$id',
      body: {
        'name': ?name,
        'is_main': ?isMain,
      },
    );
    return Branch.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  /// Uploads a new organization logo; returns the storage path.
  Future<String?> uploadLogo({
    required List<int> bytes,
    required String filename,
  }) async {
    final res = await _ref.read(apiClientProvider).postMultipart(
      '/settings/organization/logo',
      bytes: bytes,
      filename: filename,
    );
    return (res as Map?)?['data']?['logo_url'] as String?;
  }

  Future<void> removeLogo() async {
    await _ref.read(apiClientProvider).delete('/settings/organization/logo');
  }

  /// Raw logo bytes for the caller's own organization — used for
  /// in-app preview and for embedding into generated PDFs. Returns
  /// null when no logo is set.
  Future<List<int>?> logoBytes() async {
    try {
      return await _ref
          .read(apiClientProvider)
          .getBytes('/settings/organization/logo');
    } catch (_) {
      return null;
    }
  }

  Future<OrganizationSettings> updateOrganization({
    String? name,
    String? timezone,
  }) async {
    final res = await _ref.read(apiClientProvider).put(
      '/settings/organization',
      body: {
        'name': ?name,
        'timezone': ?timezone,
      },
    );
    return OrganizationSettings.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<List<Branch>> branches() async {
    final res = await _ref.read(apiClientProvider).get('/branches');
    return ((res as Map?)?['data'] as List? ?? res as List? ?? const [])
        .map((e) => Branch.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Paginated<AppUser>> users(ListQuery query) async {
    final res = await _ref
        .read(apiClientProvider)
        .get('/users', query: query.toQuery());
    return Paginated.fromJson(
      Map<String, dynamic>.from(res as Map? ?? const {}),
      AppUser.fromJson,
    );
  }

  Future<AppUser> createUser(Map<String, dynamic> body) async {
    final res = await _ref.read(apiClientProvider).post('/users', body: body);
    return AppUser.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<AppUser> updateUser(int id, Map<String, dynamic> body) async {
    final res =
        await _ref.read(apiClientProvider).put('/users/$id', body: body);
    return AppUser.fromJson(
      Map<String, dynamic>.from((res as Map?)?['data'] as Map? ?? const {}),
    );
  }

  Future<void> setUserDisabled(int id, bool disabled) async {
    await _ref
        .read(apiClientProvider)
        .post('/users/$id/disabled', body: {'disabled': disabled});
  }

  Future<void> resetUserPassword(int id, String password) async {
    await _ref
        .read(apiClientProvider)
        .post('/users/$id/reset-password', body: {'password': password});
  }

  Future<List<Map<String, dynamic>>> roles() async {
    final res = await _ref.read(apiClientProvider).get('/roles');
    return ((res as Map?)?['data'] as List? ?? res as List? ?? const [])
        .cast<Map<String, dynamic>>();
  }

  /// Module configuration (loan / interest / penalty / discount
  /// thresholds) as a flat map — keyed by the section name.
  Future<Map<String, dynamic>> configuration(String section) async {
    final res =
        await _ref.read(apiClientProvider).get('/settings/config/$section');
    return Map<String, dynamic>.from(
      (res as Map?)?['data'] as Map? ?? res ?? const {},
    );
  }

  Future<void> saveConfiguration(
    String section,
    Map<String, dynamic> body,
  ) async {
    await _ref
        .read(apiClientProvider)
        .put('/settings/config/$section', body: body);
  }

  Future<Map<String, dynamic>> subscription() async {
    final res =
        await _ref.read(apiClientProvider).get('/settings/subscription');
    return Map<String, dynamic>.from(
      (res as Map?)?['data'] as Map? ?? res ?? const {},
    );
  }
}
