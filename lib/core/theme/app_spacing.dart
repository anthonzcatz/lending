/// 4-point spacing system (§C4). Use these instead of literal doubles.
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 40;
  static const double massive = 48;

  /// Standard page horizontal padding.
  static const double pagePadding = lg;

  /// Standard vertical gap between content sections on a page.
  static const double sectionGap = xxl;

  /// Standard gap between list items / cards.
  static const double itemGap = md;
}
