import 'package:flutter/material.dart';

/// Centralized color tokens for the lending app.
///
/// Semantic meaning is stable across light/dark schemes:
/// - primary: deep professional navy (brand, primary actions)
/// - secondary: muted blue (secondary emphasis, charts)
/// - success: professional green (paid, collected, settled)
/// - warning: amber (due soon, pending approval)
/// - danger: muted red (overdue, reversal, destructive)
abstract final class AppColors {
  // ── Brand ──────────────────────────────────────────────────────────
  static const Color primary = Color(0xFF1B3A5C); // deep professional navy
  static const Color primaryLight = Color(0xFF2E5A88);
  static const Color primaryDark = Color(0xFF0F2640);
  static const Color secondary = Color(0xFF5B7FA6); // muted blue
  static const Color accent = Color(0xFF2D9CDB); // links / info accents

  // ── Semantic ───────────────────────────────────────────────────────
  static const Color success = Color(0xFF2E7D5B);
  static const Color successSoft = Color(0xFFE3F2EB);
  static const Color warning = Color(0xFFB7791F);
  static const Color warningSoft = Color(0xFFFBF0DC);
  static const Color danger = Color(0xFFB33A3A);
  static const Color dangerSoft = Color(0xFFF8E3E3);
  static const Color info = Color(0xFF2D6FA6);
  static const Color infoSoft = Color(0xFFE1EDF7);

  // ── Light scheme neutrals ──────────────────────────────────────────
  static const Color background = Color(0xFFF4F6F9); // light neutral
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFEEF1F5);
  static const Color textPrimary = Color(0xFF1F2A37); // dark slate
  static const Color textSecondary = Color(0xFF5F6B7A); // neutral gray
  static const Color textMuted = Color(0xFF8A94A3);
  static const Color border = Color(0xFFDDE3EA);
  static const Color divider = Color(0xFFE7EBF0);

  // ── Dark scheme neutrals ───────────────────────────────────────────
  static const Color darkBackground = Color(0xFF10151C);
  static const Color darkSurface = Color(0xFF1A212C);
  static const Color darkSurfaceVariant = Color(0xFF232B38);
  static const Color darkTextPrimary = Color(0xFFE8ECF1);
  static const Color darkTextSecondary = Color(0xFFA7B1BE);
  static const Color darkTextMuted = Color(0xFF7A8595);
  static const Color darkBorder = Color(0xFF2E3846);
  static const Color darkDivider = Color(0xFF28313E);
  static const Color darkPrimary = Color(0xFF6C9BD1);

  static const ColorScheme lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: primary,
    onPrimary: Colors.white,
    primaryContainer: Color(0xFFD9E4F0),
    onPrimaryContainer: Color(0xFF0E2438),
    secondary: secondary,
    onSecondary: Colors.white,
    secondaryContainer: Color(0xFFE0E9F2),
    onSecondaryContainer: Color(0xFF1A3049),
    tertiary: accent,
    onTertiary: Colors.white,
    error: danger,
    onError: Colors.white,
    errorContainer: dangerSoft,
    onErrorContainer: Color(0xFF5C1A1A),
    surface: surface,
    onSurface: textPrimary,
    surfaceContainerHighest: surfaceVariant,
    onSurfaceVariant: textSecondary,
    outline: border,
    outlineVariant: divider,
    shadow: Color(0x1A000000),
    scrim: Color(0x80000000),
    inverseSurface: Color(0xFF2A3441),
    onInverseSurface: Color(0xFFEFF2F6),
    inversePrimary: Color(0xFF9DC0E3),
  );

  static const ColorScheme darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: darkPrimary,
    onPrimary: Color(0xFF0B2237),
    primaryContainer: Color(0xFF1E3A55),
    onPrimaryContainer: Color(0xFFD3E5F6),
    secondary: Color(0xFF8FA9C4),
    onSecondary: Color(0xFF10202F),
    secondaryContainer: Color(0xFF2A3B4E),
    onSecondaryContainer: Color(0xFFD7E2EE),
    tertiary: Color(0xFF7CC4EA),
    onTertiary: Color(0xFF0A2434),
    error: Color(0xFFE08A8A),
    onError: Color(0xFF4A1414),
    errorContainer: Color(0xFF5B2424),
    onErrorContainer: Color(0xFFF5D6D6),
    surface: darkSurface,
    onSurface: darkTextPrimary,
    surfaceContainerHighest: darkSurfaceVariant,
    onSurfaceVariant: darkTextSecondary,
    outline: darkBorder,
    outlineVariant: darkDivider,
    shadow: Color(0x66000000),
    scrim: Color(0x99000000),
    inverseSurface: Color(0xFFE4E8ED),
    onInverseSurface: Color(0xFF21282F),
    inversePrimary: Color(0xFF2E5A88),
  );

  // ── Status helpers (loan / payment / collection statuses) ──────────
  static const Map<String, Color> statusColors = {
    'active': success,
    'paid': success,
    'settled': success,
    'approved': info,
    'disbursed': info,
    'pending': warning,
    'partial': info,
    'due_soon': warning,
    'draft': textMuted,
    'overdue': danger,
    'rejected': danger,
    'reversed': danger,
    'closed': textSecondary,
    'defaulted': danger,
    'written_off': textSecondary,
    'voided': textSecondary,
    'blacklisted': danger,
    'watch': warning,
    'normal': success,
    'open': warning,
    'kept': success,
    'broken': danger,
  };

  /// Ordered, colorblind-conscious categorical palette for charts
  /// on light surfaces.
  static const List<Color> chartPalette = [
    Color(0xFF1B3A5C),
    Color(0xFF2E7D5B),
    Color(0xFF2D9CDB),
    Color(0xFFB7791F),
    Color(0xFF7E57C2),
    Color(0xFF26A69A),
    Color(0xFFB33A3A),
    Color(0xFF8A94A3),
  ];

  /// Same categorical ordering lightened for dark surfaces — deep
  /// tones like navy and forest green are nearly invisible on the
  /// dark background, so every entry is its high-contrast variant.
  static const List<Color> chartPaletteDark = [
    Color(0xFF7EA8D8),
    Color(0xFF6FCF9F),
    Color(0xFF5BB8EB),
    Color(0xFFE3B55B),
    Color(0xFFA584E0),
    Color(0xFF4EC9BC),
    Color(0xFFE08A8A),
    Color(0xFFA7B1BE),
  ];

  /// Brightness-aware categorical palette for chart series.
  static List<Color> chartPaletteFor(Brightness brightness) =>
      brightness == Brightness.dark ? chartPaletteDark : chartPalette;

  /// Brightness-aware semantic accents for small visualization
  /// elements (legend dots, split bars) — the deep base tones are
  /// too dark to read on dark surfaces.
  static Color primaryAccentFor(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFF7EA8D8) : primary;

  static Color successAccentFor(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFF6FCF9F) : success;

  static Color infoAccentFor(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFF5BB8EB) : info;

  static Color warningAccentFor(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFFE3B55B) : warning;

  static Color dangerAccentFor(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFFE08A8A) : danger;

  /// Primary series color for line/bar charts, brightness-aware.
  static Color chartSeriesPrimary(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFF7EA8D8) : primary;

  /// Secondary series color (comparison bars), brightness-aware.
  static Color chartSeriesSecondary(Brightness brightness) =>
      brightness == Brightness.dark ? const Color(0xFFE08A8A) : danger;
}
