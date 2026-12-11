import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the API token in platform secure storage and the lightweight
/// session profile in shared preferences.
class TokenStorage {
  TokenStorage({
    FlutterSecureStorage? secureStorage,
    SharedPreferences? prefs,
  })  : _secure = secureStorage ?? const FlutterSecureStorage(),
        _prefs = prefs;

  final FlutterSecureStorage _secure;
  SharedPreferences? _prefs;

  static const _tokenKey = 'api_token';
  static const _userKey = 'session_user';

  Future<SharedPreferences> get _preferences async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<String?> readToken() => _secure.read(key: _tokenKey);
  Future<void> writeToken(String token) =>
      _secure.write(key: _tokenKey, value: token);

  Future<String?> readUserJson() async => (await _preferences).getString(_userKey);
  Future<void> writeUserJson(String json) async =>
      (await _preferences).setString(_userKey, json);

  Future<void> clear() async {
    await _secure.delete(key: _tokenKey);
    (await _preferences).remove(_userKey);
  }
}
