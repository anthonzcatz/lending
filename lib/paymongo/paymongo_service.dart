import 'dart:convert';

import 'package:lending_app/paymongo/paymongo_keys.dart';
import 'package:http/http.dart' as http;

/// PayMongo QR Ph (dynamic QR) service.
///
/// Flow (Payment Acceptance QR Ph):
///   1. Create a Payment Intent with `payment_method_allowed: ['qrph']`
///      -> returns `id` and `client_key`.
///   2. Create a Payment Method of `type: 'qrph'`.
///   3. Attach the Payment Method to the Payment Intent
///      -> response `next_action.code.image_url` is a Base64 QR image
///         that encodes the exact amount (single-use, ~30 min expiry).
///   4. Poll `retrievePaymentIntent` until status is `succeeded`.
///
/// Keys are provided via --dart-define so no secrets are committed:
///   flutter run \
///     --dart-define=PAYMONGO_SECRET_KEY=sk_test_xxxxx \
///     --dart-define=PAYMONGO_PUBLIC_KEY=pk_test_xxxxx
///
/// WARNING: creating a Payment Intent requires the SECRET key. Bundling it
/// inside the app is acceptable ONLY for local testing with sk_test_ keys.
/// In production, your backend must create the intent and return only the
/// `id` + `client_key`; the app should use the public key for steps 2-3.
class PaymongoService {
  PaymongoService({http.Client? client}) : _client = client ?? http.Client();

  static const String _baseUrl = 'https://api.paymongo.com/v1';

  static const String secretKey = String.fromEnvironment(
    'PAYMONGO_SECRET_KEY',
    defaultValue: kPaymongoSecretKey,
  );
  static const String publicKey = String.fromEnvironment(
    'PAYMONGO_PUBLIC_KEY',
    defaultValue: kPaymongoPublicKey,
  );

  final http.Client _client;

  static bool get isConfigured =>
      secretKey.isNotEmpty && publicKey.isNotEmpty;

  static String _auth(String key) =>
      'Basic ${base64Encode(utf8.encode('$key:'))}';

  Map<String, String> _headers(String key) => <String, String>{
        'Content-Type': 'application/json',
        'Authorization': _auth(key),
      };

  Map<String, dynamic> _decode(http.Response res) {
    final Map<String, dynamic> body =
        jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      final List<dynamic>? errors = body['errors'] as List<dynamic>?;
      final String detail = errors != null && errors.isNotEmpty
          ? (errors.first as Map<String, dynamic>)['detail']?.toString() ??
              res.body
          : res.body;
      throw PaymongoException(res.statusCode, detail);
    }
    return body;
  }

  /// Step 1 — create a Payment Intent. [amountCentavos] is the amount in
  /// centavos (e.g. PHP 150.00 -> 15000). Returns `id` + `client_key`.
  Future<PaymongoPaymentIntent> createPaymentIntent({
    required int amountCentavos,
    List<String> paymentMethodAllowed = const <String>['qrph'],
    String currency = 'PHP',
    String? description,
  }) async {
    final Map<String, dynamic> body = _decode(await _client.post(
      Uri.parse('$_baseUrl/payment_intents'),
      headers: _headers(secretKey),
      body: jsonEncode(<String, dynamic>{
        'data': <String, dynamic>{
          'attributes': <String, dynamic>{
            'amount': amountCentavos,
            'currency': currency,
            'payment_method_allowed': paymentMethodAllowed,
            'description': ?description,
          },
        },
      }),
    ));
    final Map<String, dynamic> data =
        body['data'] as Map<String, dynamic>;
    final Map<String, dynamic> attrs =
        data['attributes'] as Map<String, dynamic>;
    return PaymongoPaymentIntent(
      id: data['id'] as String,
      clientKey: attrs['client_key'] as String,
      status: attrs['status'] as String? ?? '',
    );
  }

  /// Step 2 — create a Payment Method of [type] (`qrph`, `gcash`, ...).
  /// [expirySeconds] (60-9000) applies to `qrph` only.
  /// [billing] (name/email/phone) is required for e-wallets like `gcash`.
  Future<String> createPaymentMethod({
    required String type,
    Map<String, String>? billing,
    int? expirySeconds,
  }) async {
    final Map<String, dynamic> body = _decode(await _client.post(
      Uri.parse('$_baseUrl/payment_methods'),
      headers: _headers(publicKey),
      body: jsonEncode(<String, dynamic>{
        'data': <String, dynamic>{
          'attributes': <String, dynamic>{
            'type': type,
            'expiry_seconds': ?expirySeconds,
            'billing': ?billing,
          },
        },
      }),
    ));
    return (body['data'] as Map<String, dynamic>)['id'] as String;
  }

  /// Step 2 (QR Ph) — create a `qrph` Payment Method. [expirySeconds]
  /// (60-9000) controls how long the QR stays valid; default is 1800.
  Future<String> createQrPhPaymentMethod({int expirySeconds = 1800}) =>
      createPaymentMethod(type: 'qrph', expirySeconds: expirySeconds);

  /// Step 3 — attach the Payment Method. On success the intent status is
  /// `awaiting_next_action` and `next_action.code.image_url` holds the QR.
  Future<PaymongoPaymentIntent> attachPaymentMethod({
    required String intentId,
    required String paymentMethodId,
    required String clientKey,
    String? returnUrl,
  }) async {
    final Map<String, dynamic> body = _decode(await _client.post(
      Uri.parse('$_baseUrl/payment_intents/$intentId/attach'),
      headers: _headers(publicKey),
      body: jsonEncode(<String, dynamic>{
        'data': <String, dynamic>{
          'attributes': <String, dynamic>{
            'payment_method': paymentMethodId,
            'client_key': clientKey,
            'return_url': ?returnUrl,
          },
        },
      }),
    ));
    return PaymongoPaymentIntent.fromJson(
        body['data'] as Map<String, dynamic>);
  }

  /// Step 4 — poll the intent status (`awaiting_next_action`,
  /// `awaiting_payment_method`, `processing`, `succeeded`, ...).
  Future<PaymongoPaymentIntent> retrievePaymentIntent(String intentId) async {
    final Map<String, dynamic> body = _decode(await _client.get(
      Uri.parse('$_baseUrl/payment_intents/$intentId'),
      headers: _headers(secretKey),
    ));
    return PaymongoPaymentIntent.fromJson(
        body['data'] as Map<String, dynamic>);
  }

  /// Convenience: runs steps 1-3 and returns the intent whose
  /// [PaymongoPaymentIntent.qrImageBase64] is ready to display.
  Future<PaymongoPaymentIntent> generateQrPh({
    required int amountCentavos,
    String currency = 'PHP',
    String? description,
    int expirySeconds = 1800,
  }) async {
    final PaymongoPaymentIntent intent = await createPaymentIntent(
      amountCentavos: amountCentavos,
      currency: currency,
      description: description,
    );
    final String methodId =
        await createQrPhPaymentMethod(expirySeconds: expirySeconds);
    return attachPaymentMethod(
      intentId: intent.id,
      paymentMethodId: methodId,
      clientKey: intent.clientKey,
    );
  }

  /// Convenience: runs steps 1-3 for GCash. The returned intent's
  /// [PaymongoPaymentIntent.redirectUrl] is the GCash-hosted checkout —
  /// open it in a browser/webview; the amount is pre-filled there.
  /// [billing] needs `name`, `email`, `phone`. [returnUrl] is where GCash
  /// sends the customer back after authorization.
  Future<PaymongoPaymentIntent> generateGcashCheckout({
    required int amountCentavos,
    required Map<String, String> billing,
    required String returnUrl,
    String currency = 'PHP',
    String? description,
  }) async {
    final PaymongoPaymentIntent intent = await createPaymentIntent(
      amountCentavos: amountCentavos,
      paymentMethodAllowed: const <String>['gcash'],
      currency: currency,
      description: description,
    );
    final String methodId = await createPaymentMethod(
      type: 'gcash',
      billing: billing,
    );
    return attachPaymentMethod(
      intentId: intent.id,
      paymentMethodId: methodId,
      clientKey: intent.clientKey,
      returnUrl: returnUrl,
    );
  }

  void dispose() => _client.close();
}

class PaymongoPaymentIntent {
  PaymongoPaymentIntent({
    required this.id,
    required this.clientKey,
    required this.status,
    this.qrImageBase64,
    this.redirectUrl,
  });

  factory PaymongoPaymentIntent.fromJson(Map<String, dynamic> data) {
    final Map<String, dynamic> attrs =
        data['attributes'] as Map<String, dynamic>;
    final Map<String, dynamic>? nextAction =
        attrs['next_action'] as Map<String, dynamic>?;
    final Map<String, dynamic>? code =
        nextAction?['code'] as Map<String, dynamic>?;
    final Map<String, dynamic>? redirect =
        nextAction?['redirect'] as Map<String, dynamic>?;
    return PaymongoPaymentIntent(
      id: data['id'] as String,
      clientKey: attrs['client_key'] as String? ?? '',
      status: attrs['status'] as String? ?? '',
      qrImageBase64: code?['image_url'] as String?,
      redirectUrl: redirect?['url'] as String?,
    );
  }

  final String id;
  final String clientKey;
  final String status;

  /// Base64 PNG from `next_action.code.image_url` (QR Ph). May be a raw
  /// base64 string or a `data:image/png;base64,...` URI.
  final String? qrImageBase64;

  /// `next_action.redirect.url` — provider checkout page for e-wallets
  /// (GCash, Maya, GrabPay, ShopeePay). Open this to let the customer pay.
  final String? redirectUrl;

  bool get isPaid => status == 'succeeded';
  bool get isAwaitingPayment => status == 'awaiting_next_action';
}

class PaymongoException implements Exception {
  PaymongoException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => 'PaymongoException($statusCode): $message';
}
