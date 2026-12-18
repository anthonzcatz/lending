import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../shared/models/user.dart';
import '../data/auth_repository.dart';

/// Session states drive the router guard.
enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  const AuthState({this.status = AuthStatus.unknown, this.user});

  final AuthStatus status;
  final AppUser? user;

  AuthState copyWith({AuthStatus? status, AppUser? user}) =>
      AuthState(status: status ?? this.status, user: user ?? this.user);
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    // Session invalidation mid-flight (token revoked, password reset by
    // an admin, account disabled, or logout on another device) surfaces
    // as a 401 on the next API call — drop straight back to signed-out
    // so the router returns to login instead of dead-ending every page
    // on error screens.
    ref.read(apiClientProvider).onUnauthorized = () {
      if (state.status != AuthStatus.authenticated) return;
      final storage = ref.read(tokenStorageProvider);
      storage.clear();
      ref.read(apiClientProvider).setToken(null);
      state = const AuthState(status: AuthStatus.unauthenticated);
    };
    ref.read(apiClientProvider).onPasswordChangeRequired = () {
      final user = state.user;
      if (state.status != AuthStatus.authenticated ||
          user == null ||
          user.mustChangePassword) {
        return;
      }
      final userJson = user.toJson()
        ..['must_change_password'] = true;
      state = AuthState(
        status: AuthStatus.authenticated,
        user: AppUser.fromJson(userJson),
      );
    };
    Future.microtask(restore);
    return const AuthState();
  }

  Future<void> restore() async {
    final user = await ref.read(authRepositoryProvider).restore();
    state = AuthState(
      status: user == null ? AuthStatus.unauthenticated : AuthStatus.authenticated,
      user: user,
    );
  }

  Future<void> login({required String email, required String password}) async {
    final user = await ref
        .read(authRepositoryProvider)
        .login(email: email, password: password);
    state = AuthState(status: AuthStatus.authenticated, user: user);
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}
