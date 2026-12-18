import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/providers/app_providers.dart';
import '../../../shared/models/user.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref),
);

class AuthRepository {
  AuthRepository(this._ref);
  final Ref _ref;

  /// POST /auth/login — returns the authenticated user on success.
  Future<AppUser> login({
    required String email,
    required String password,
    String deviceName = 'flutter-app',
  }) async {
    final client = _ref.read(apiClientProvider);
    final response = await client.post('/auth/login', body: {
        'email': email,
        'password': password,
        'device_name': deviceName,
      });
    if (response is! Map<String, dynamic> ||
        response['access_token'] is! String) {
      throw const ApiException(message: 'Unexpected login response.');
    }
    final token = response['access_token'] as String;
    final userJson = Map<String, dynamic>.from(
      response['user'] as Map? ?? const {},
    );
    final storage = _ref.read(tokenStorageProvider);
    await storage.writeToken(token);
    client.setToken(token);
    final user = AppUser.fromJson(userJson);
    await storage.writeUserJson(jsonEncode(user.toJson()));
    return user;
  }

  /// Restore a persisted session, validating the token against /auth/me.
  Future<AppUser?> restore() async {
    final storage = _ref.read(tokenStorageProvider);
    final token = await storage.readToken();
    if (token == null) return null;
    final client = _ref.read(apiClientProvider)..setToken(token);
    try {
      final response = await client.get('/auth/me');
      final user = AppUser.fromJson(
        Map<String, dynamic>.from(response as Map? ?? const {}),
      );
      await storage.writeUserJson(jsonEncode(user.toJson()));
      return user;
    } on ApiException catch (e) {
      if (e.isUnauthorized || e.isForbidden) {
        await storage.clear();
        client.setToken(null);
        return null;
      }
      // Server unreachable — fall back to cached profile so the app
      // still opens offline (read-only until API calls succeed).
      final cached = await storage.readUserJson();
      if (cached != null) {
        try {
          return AppUser.fromJson(jsonDecode(cached) as Map<String, dynamic>);
        } catch (_) {}
      }
      return null;
    }
  }

  Future<void> logout() async {
    final client = _ref.read(apiClientProvider);
    try {
      await client.post('/auth/logout');
    } catch (_) {
      // Best effort — local session is cleared regardless.
    }
    await _ref.read(tokenStorageProvider).clear();
    client.setToken(null);
  }
}
