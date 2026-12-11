/// Typed API failure surfaced to repositories and UI states.
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.errors = const {},
  });

  final String message;
  final int? statusCode;

  /// Laravel validation errors: field -> messages.
  final Map<String, List<String>> errors;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isValidation => statusCode == 422;
  bool get isNetwork => statusCode == null;

  /// First validation error per field, for inline form errors.
  Map<String, String> get fieldErrors => errors.map(
        (key, value) => MapEntry(key, value.isEmpty ? '' : value.first),
      );

  @override
  String toString() => 'ApiException($statusCode): $message';
}
