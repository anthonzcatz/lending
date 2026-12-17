class RepaymentScheduleRules {
  const RepaymentScheduleRules._();

  static DateTime dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static DateTime termEndDate(DateTime releaseDate, int termMonths) {
    final release = dateOnly(releaseDate);
    final month = DateTime(release.year, release.month + termMonths, 1);
    final lastDay = DateTime(month.year, month.month + 1, 0).day;

    return DateTime(
      month.year,
      month.month,
      release.day > lastDay ? lastDay : release.day,
    );
  }

  static DateTime firstPaymentDate({
    required String frequency,
    required DateTime releaseDate,
    int? monthlyDay,
    DateTime? requestedDate,
  }) {
    final release = dateOnly(releaseDate);

    return switch (frequency) {
      'weekly' =>
        requestedDate == null
            ? release.add(const Duration(days: 7))
            : dateOnly(requestedDate),
      'every_15_days' =>
        requestedDate == null
            ? release.add(const Duration(days: 15))
            : dateOnly(requestedDate),
      _ =>
        requestedDate == null
            ? nextMonthlyPaymentDate(release, monthlyDay ?? release.day)
            : dateOnly(requestedDate),
    };
  }

  static DateTime nextDateAfterRelease({
    required String frequency,
    required DateTime releaseDate,
    int? monthlyDay,
    DateTime? anchorDate,
  }) {
    final release = dateOnly(releaseDate);
    if (frequency == 'monthly') {
      return nextMonthlyPaymentDate(
        release,
        monthlyDay ?? anchorDate?.day ?? release.day,
      );
    }

    if (anchorDate == null) {
      return firstPaymentDate(frequency: frequency, releaseDate: release);
    }

    final anchor = dateOnly(anchorDate);
    if (anchor.isAfter(release)) return anchor;

    final intervalDays = frequency == 'weekly' ? 7 : 15;
    final elapsedDays = release.difference(anchor).inDays;
    final periods = elapsedDays ~/ intervalDays + 1;

    return anchor.add(Duration(days: periods * intervalDays));
  }

  static DateTime nextMonthlyPaymentDate(DateTime releaseDate, int day) {
    final release = dateOnly(releaseDate);

    DateTime dateForMonth(int year, int month) {
      final lastDay = DateTime(year, month + 1, 0).day;
      final clampedDay = day < 1
          ? 1
          : day > lastDay
          ? lastDay
          : day;
      return DateTime(year, month, clampedDay);
    }

    var candidate = dateForMonth(release.year, release.month);
    if (!candidate.isAfter(release)) {
      final nextMonth = DateTime(release.year, release.month + 1);
      candidate = dateForMonth(nextMonth.year, nextMonth.month);
    }

    return candidate;
  }

  static String frequencyLabel(String frequency) => switch (frequency) {
    'weekly' => 'Weekly',
    'every_15_days' => 'Every 15 days',
    _ => 'Monthly',
  };
}
