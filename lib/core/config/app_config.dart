import 'package:flutter/foundation.dart';

/// Environment-driven application configuration.
///
/// The API base URL is injected at build/run time (§A2 — never hardcode
/// production URLs through source):
///
///   flutter run --dart-define=API_BASE_URL=https://api.your-domain.com/api/v1
///
/// Defaults target the local Laravel dev server (`php artisan serve`):
/// - Physical Android devices reach the host via `adb reverse tcp:8000`
///   through 127.0.0.1; Android emulators support `adb reverse` too.
///   If you prefer the emulator's host alias instead, pass
///   `--dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1`.
/// - Windows / iOS simulator / desktop use 127.0.0.1 directly.
abstract final class AppConfig {
  static const String _definedBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get apiBaseUrl {
    if (_definedBaseUrl.isNotEmpty) return _definedBaseUrl;
    if (kReleaseMode) {
      throw StateError(
        'API_BASE_URL must be provided when building a release app.',
      );
    }
    return 'http://127.0.0.1:8000/api/v1';
  }

  static const String appName = 'Lending';
  static const Duration httpTimeout = Duration(seconds: 20);
  static const Duration longHttpTimeout = Duration(seconds: 45);

  /// Page size used by paginated list endpoints.
  static const int defaultPageSize = 20;

  /// Search debounce used by all searchable lists (§ interaction rules).
  static const Duration searchDebounce = Duration(milliseconds: 350);
}
