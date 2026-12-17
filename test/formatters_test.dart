import 'package:flutter_test/flutter_test.dart';
import 'package:lending_app/core/utils/formatters.dart';

void main() {
  group('Formatters.date', () {
    test('uses month-day-year order', () {
      expect(Formatters.date(DateTime(2026, 12, 17)), 'Dec 17, 2026');
    });

    test('date ranges show the year on both dates', () {
      expect(
        Formatters.dateRange(DateTime(2026, 11, 17), DateTime(2026, 12, 17)),
        'Nov 17, 2026 – Dec 17, 2026',
      );
    });

    test('same-day ranges render a single date', () {
      final day = DateTime(2026, 12, 17);
      expect(Formatters.dateRange(day, day), 'Dec 17, 2026');
    });
  });

  group('Formatters.auto', () {
    test('ISO date renders as friendly date', () {
      expect(Formatters.auto('2026-12-11'), 'Dec 11, 2026');
    });

    test('ISO datetime at UTC midnight renders as date only', () {
      final out = Formatters.auto('2026-12-16T00:00:00.000000Z');
      expect(out, 'Dec 16, 2026');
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

    test('year-month periods render as month and year', () {
      expect(Formatters.auto('2026-12'), 'Dec 2026');
    });

    test('ISO weeks render as their week-start date', () {
      expect(Formatters.auto('2026-W50'), 'Dec 7, 2026');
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
