import 'dart:math';

/// Generates a unique client operation key for safe retry of financial
/// mutations. The key must be retained across retries of the same user
/// action and regenerated when the payload changes.
String newIdempotencyKey(String prefix) {
  final random = Random.secure();
  final token = List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  return '$prefix-${DateTime.now().microsecondsSinceEpoch}-$token';
}
