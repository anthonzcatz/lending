/// Layout dimension tokens — breakpoints (§D adaptive layout),
/// content widths and common control sizes.
abstract final class AppDimensions {
  // ── Adaptive breakpoints (logical pixels) ──────────────────────────
  static const double compactMax = 600;
  static const double mediumMax = 840;

  // ── Readable max content widths (never stretch a mobile layout) ────
  static const double contentMaxWidth = 720;
  static const double wideContentMaxWidth = 1200;
  static const double formMaxWidth = 520;

  // ── Navigation ─────────────────────────────────────────────────────
  static const double navRailWidth = 80;
  static const double sidebarWidth = 260;

  // ── Controls ───────────────────────────────────────────────────────
  static const double buttonHeight = 48;
  static const double buttonHeightSmall = 36;
  static const double fieldHeight = 48;
  static const double minTouchTarget = 44;
  static const double appBarHeight = 56;

  // ── Cards & lists ──────────────────────────────────────────────────
  static const double cardPadding = 16;
  static const double listTileHeight = 64;
  static const double kpiCardMinWidth = 160;
}

/// Resolved layout class for the current window width.
enum LayoutClass { compact, medium, expanded }

LayoutClass layoutClassFor(double width) {
  if (width < AppDimensions.compactMax) return LayoutClass.compact;
  if (width < AppDimensions.mediumMax) return LayoutClass.medium;
  return LayoutClass.expanded;
}
