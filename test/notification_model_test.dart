import 'package:flutter_test/flutter_test.dart';

import 'package:lending_app/shared/models/organization.dart';

void main() {
  test('AppNotification preserves UUID and operational references', () {
    const id = 'f5ae5b7b-c13e-41c6-9b9a-0ff0d22c8c93';

    final notification = AppNotification.fromJson({
      'id': id,
      'title': 'Payment posted',
      'body': 'Payment received.',
      'type': 'payment_posted',
      'loan_id': 24,
      'payment_id': 61,
      'read_at': null,
      'created_at': '2026-12-17T12:00:00Z',
    });

    expect(notification.id, id);
    expect(notification.loanId, 24);
    expect(notification.paymentId, 61);
    expect(notification.read, isFalse);
  });
}
