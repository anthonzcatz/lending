import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'api_exception.dart';

/// Thin HTTP client for the Laravel REST API.
///
/// - Injects the Bearer token when present.
/// - Sends/accepts JSON only; gzip is negotiated automatically.
/// - Maps non-2xx responses to [ApiException] with Laravel's
///   `message` / `errors` envelope preserved.
class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _baseUrl = baseUrl ?? AppConfig.apiBaseUrl;

  final http.Client _client;
  final String _baseUrl;

  String? _bearerToken;
  void setToken(String? token) => _bearerToken = token;

  /// Fired when the server rejects the session token (revoked, expired,
  /// or the account was disabled). The auth layer uses this to drop back
  /// to signed-out state instead of dead-ending every page on error
  /// screens. Only fires for requests that carried a token.
  void Function()? onUnauthorized;

  /// Fired when the server requires a password change before any other
  /// operational endpoint may be used (HTTP 409).
  void Function()? onPasswordChangeRequired;

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final q = query?.map(
      (key, value) => MapEntry(key, value?.toString() ?? ''),
    )
      ?..removeWhere((key, value) => value.isEmpty);
    return Uri.parse('$_baseUrl$path').replace(queryParameters: q);
  }

  Map<String, String> get _headers => {
        HttpHeaders.acceptHeader: 'application/json',
        HttpHeaders.contentTypeHeader: 'application/json',
        if (_bearerToken != null)
          HttpHeaders.authorizationHeader: 'Bearer $_bearerToken',
      };

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    Duration? timeout,
  }) =>
      _send(
        () => _client.get(_uri(path, query), headers: _headers),
        timeout: timeout,
      );

  Future<dynamic> post(String path, {Map<String, dynamic>? body}) => _send(
        () => _client.post(
          _uri(path),
          headers: _headers,
          body: jsonEncode(body ?? const {}),
        ),
      );

  Future<dynamic> put(String path, {Map<String, dynamic>? body}) => _send(
        () => _client.put(
          _uri(path),
          headers: _headers,
          body: jsonEncode(body ?? const {}),
        ),
      );

  Future<dynamic> delete(String path) => _send(
        () => _client.delete(_uri(path), headers: _headers),
      );

  /// POST multipart/form-data — for file uploads. [bytes] is the file
  /// content, [filename] the client-side name, [fields] extra form
  /// fields (e.g. document type).
  Future<dynamic> postMultipart(
    String path, {
    required List<int> bytes,
    required String filename,
    String fileField = 'file',
    Map<String, String> fields = const {},
  }) =>
      _send(() {
        final request = http.MultipartRequest('POST', _uri(path))
          ..headers.addAll({
            HttpHeaders.acceptHeader: 'application/json',
            if (_bearerToken != null)
              HttpHeaders.authorizationHeader: 'Bearer $_bearerToken',
          })
          ..fields.addAll(fields)
          ..files.add(http.MultipartFile.fromBytes(
            fileField,
            bytes,
            filename: filename,
          ));
        return _client
            .send(request)
            .then(http.Response.fromStream);
      });

  /// GET a binary resource (e.g. a document download). Returns the
  /// response bytes; throws [ApiException] on non-2xx like other verbs.
  Future<List<int>> getBytes(String path) async {
    final http.Response response;
    try {
      response = await _client
          .get(_uri(path), headers: {
            if (_bearerToken != null)
              HttpHeaders.authorizationHeader: 'Bearer $_bearerToken',
          })
          .timeout(AppConfig.httpTimeout);
    } on SocketException {
      throw const ApiException(
        message: 'Cannot reach the server. Check your internet connection.',
      );
    } on TimeoutException {
      throw const ApiException(
        message: 'The server took too long to respond. Please try again.',
      );
    } on http.ClientException {
      throw const ApiException(
        message: 'Network error while contacting the server.',
      );
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    _decode(response); // throws the mapped ApiException
    throw ApiException(
      message: 'Unexpected server error (${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }

  Future<dynamic> _send(
    Future<http.Response> Function() request, {
    Duration? timeout,
  }) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout ?? AppConfig.httpTimeout);
    } on SocketException {
      throw const ApiException(
        message: 'Cannot reach the server. Check your internet connection.',
      );
    } on TimeoutException {
      throw const ApiException(
        message: 'The server took too long to respond. Please try again.',
      );
    } on http.ClientException {
      throw const ApiException(
        message: 'Network error while contacting the server.',
      );
    }
    return _decode(response);
  }

  dynamic _decode(http.Response response) {
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      body = null;
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    if (response.statusCode == 401 && _bearerToken != null) {
      onUnauthorized?.call();
    }
    if (response.statusCode == 403 &&
        _bearerToken != null &&
        body is Map<String, dynamic> &&
        body['code'] == 'account_disabled') {
      onUnauthorized?.call();
    }
    if (response.statusCode == 409 && _bearerToken != null) {
      onPasswordChangeRequired?.call();
    }

    String message = 'Unexpected server error (${response.statusCode}).';
    Map<String, List<String>> errors = const {};
    if (body is Map<String, dynamic>) {
      if (body['message'] is String) message = body['message'] as String;
      if (body['errors'] is Map) {
        errors = (body['errors'] as Map).map(
          (key, value) => MapEntry(
            key.toString(),
            (value is List) ? value.map((e) => e.toString()).toList() : [value.toString()],
          ),
        );
      }
    }
    throw ApiException(
      message: message,
      statusCode: response.statusCode,
      errors: errors,
    );
  }
}
