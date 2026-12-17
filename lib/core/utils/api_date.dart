/// Parses API calendar-date values without applying timezone conversion.
///
/// Laravel date columns may be serialized either as `YYYY-MM-DD` or as
/// UTC midnight (`YYYY-MM-DDT00:00:00.000000Z`). Converting the latter
/// with `toLocal()` can move the displayed calendar date back one day in
/// negative-offset timezones, so date-only fields must keep their original
/// year/month/day.
DateTime? parseApiDate(Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  final trimmed = value.trim();
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(trimmed);
  if (match != null) {
    return DateTime(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  }
  return DateTime.tryParse(trimmed)?.toLocal();
}
