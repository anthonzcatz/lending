import 'package:intl/intl.dart';

/// Currency / date / number formatting helpers.
///
/// Currency defaults to Philippine peso — the app's operating currency —
/// with tabular figures enforced by [AppTypography] on the widget side.
abstract final class Formatters {
  static final NumberFormat _peso =
      NumberFormat.currency(locale: 'en_PH', symbol: '\u20B1');
  static final NumberFormat _pesoNoCents = NumberFormat.currency(
    locale: 'en_PH',
    symbol: '\u20B1',
    decimalDigits: 0,
  );
  static final NumberFormat _number = NumberFormat('#,##0');
  static final NumberFormat _decimal = NumberFormat('#,##0.00');
  static final NumberFormat _percent = NumberFormat('0.0%');

  static String peso(num? value, {bool showCents = true}) {
    if (value == null) return '\u2014';
    return showCents ? _peso.format(value) : _pesoNoCents.format(value);
  }

  /// Compact form for KPI cards / chart ticks, e.g. ₱12.4K.
  static String pesoCompact(num? value) {
    if (value == null) return '\u2014';
    final abs = value.abs();
    if (abs >= 1000000) return '\u20B1${(value / 1000000).toStringAsFixed(1)}M';
    if (abs >= 10000) return '\u20B1${(value / 1000).toStringAsFixed(1)}K';
    return peso(value, showCents: abs < 100);
  }

  static String number(num? value) =>
      value == null ? '\u2014' : _number.format(value);
  static String decimal(num? value) =>
      value == null ? '\u2014' : _decimal.format(value);
  static String percent(num? value) =>
      value == null ? '\u2014' : _percent.format(value);

  static final DateFormat _date = DateFormat('MMM d, yyyy');
  static final DateFormat _dateShort = DateFormat('MM/dd/yy');
  static final DateFormat _dateTime = DateFormat('MMM d, yyyy \u00b7 h:mm a');
  static final DateFormat _time = DateFormat('h:mm a');

  static String date(DateTime? value) =>
      value == null ? '\u2014' : _date.format(value);
  static String dateShort(DateTime? value) =>
      value == null ? '\u2014' : _dateShort.format(value);
  static String dateTime(DateTime? value) =>
      value == null ? '\u2014' : _dateTime.format(value);
  static String time(DateTime? value) =>
      value == null ? '\u2014' : _time.format(value);

  static String relative(DateTime? value) {
    if (value == null) return '\u2014';
    final now = DateTime.now();
    final diff = now.difference(value);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return date(value);
  }

  /// "Dec 11, 2026" from an ISO-8601 API string.
  static String apiDate(String? iso) => date(_tryParse(iso));
  static String apiDateTime(String? iso) => dateTime(_tryParse(iso));

  static DateTime? _tryParse(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    return DateTime.tryParse(iso)?.toLocal();
  }

  static String titleCase(String value) => value
      .replaceAll('_', ' ')
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
      .join(' ');
}
