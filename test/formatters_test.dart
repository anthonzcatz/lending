import 'package:flutter_test/flutter_test.dart';
import 'package:lending_app/core/utils/formatters.dart';

void main() {
  group('Formatters.auto', () {
    test('ISO date renders as friendly date', () {
      expect(Formatters.auto('2026-12-11'), 'Dec 11, 2026');
    });

    test('ISO datetime at UTC midnight renders as date only', () {
      final out = Formatters.auto('2026-12-16T00:00:00.000000Z');
      expect(out, startsWith('Dec 1'));
      expect(out, isNot(contains('·')));
    });

    test('MySQL datetime with real time includes the time', () {
      final out = Formatters.auto('2026-12-10 06:55:39');
      expect(out, contains('Dec'));
      expect(out, contains('·'));
    });

    test('MySQL datetime at midnight renders as date only', () {
      final out = Formatters.auto('2026-12-10 00:00:00');
      expect(out, isNot(contains('·')));
    });

    test('non-date strings pass through unchanged', () {
      expect(Formatters.auto('RCPT-2026-000004'), 'RCPT-2026-000004');
      expect(Formatters.auto('Elena Salazar'), 'Elena Salazar');
      expect(Formatters.auto('2026-12-11 extra'), '2026-12-11 extra');
    });

    test('null and non-strings degrade gracefully', () {
      expect(Formatters.auto(null), '—');
      expect(Formatters.auto(42), '42');
    });
  });
}
