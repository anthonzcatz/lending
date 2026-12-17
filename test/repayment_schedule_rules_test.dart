import 'package:flutter_test/flutter_test.dart';
import 'package:lending_app/features/loans/application/repayment_schedule_rules.dart';

void main() {
  test('weekly first payment stays on the selected weekday', () {
    final releaseDate = DateTime(2026, 12, 15);
    final nextSaturday = DateTime(2026, 12, 19);
    final followingSaturday = DateTime(2026, 12, 26);

    expect(
      RepaymentScheduleRules.firstPaymentDate(
        frequency: 'weekly',
        releaseDate: releaseDate,
        requestedDate: nextSaturday,
      ),
      nextSaturday,
    );
    expect(
      RepaymentScheduleRules.firstPaymentDate(
        frequency: 'weekly',
        releaseDate: releaseDate,
        requestedDate: followingSaturday,
      ),
      followingSaturday,
    );
  });

  test(
    'monthly payday selects the next occurrence and clamps short months',
    () {
      expect(
        RepaymentScheduleRules.firstPaymentDate(
          frequency: 'monthly',
          releaseDate: DateTime(2026, 12, 17),
          monthlyDay: 15,
        ),
        DateTime(2027, 1, 15),
      );
      expect(
        RepaymentScheduleRules.firstPaymentDate(
          frequency: 'monthly',
          releaseDate: DateTime(2026, 12, 17),
          monthlyDay: 15,
          requestedDate: DateTime(2027, 1, 30),
        ),
        DateTime(2027, 1, 30),
      );
      expect(
        RepaymentScheduleRules.firstPaymentDate(
          frequency: 'monthly',
          releaseDate: DateTime(2027, 1, 31),
          monthlyDay: 31,
        ),
        DateTime(2027, 2, 28),
      );
    },
  );

  test('every fifteen days defaults from the actual release date', () {
    expect(
      RepaymentScheduleRules.firstPaymentDate(
        frequency: 'every_15_days',
        releaseDate: DateTime(2026, 12, 17),
      ),
      DateTime(2027, 1, 1),
    );
  });

  test('late release preserves weekly and fifteen-day cadence anchors', () {
    expect(
      RepaymentScheduleRules.nextDateAfterRelease(
        frequency: 'weekly',
        releaseDate: DateTime(2026, 12, 22),
        anchorDate: DateTime(2026, 12, 19),
      ),
      DateTime(2026, 12, 26),
    );
    expect(
      RepaymentScheduleRules.nextDateAfterRelease(
        frequency: 'every_15_days',
        releaseDate: DateTime(2027, 1, 2),
        anchorDate: DateTime(2027, 1, 1),
      ),
      DateTime(2027, 1, 16),
    );
  });

  test('term end clamps month-end release dates without overflow', () {
    expect(
      RepaymentScheduleRules.termEndDate(DateTime(2027, 1, 31), 1),
      DateTime(2027, 2, 28),
    );
  });
}
