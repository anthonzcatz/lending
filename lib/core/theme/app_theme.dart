import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_component_themes.dart';
import 'app_typography.dart';

/// Root theme wiring — light & dark ThemeData built from tokens.
abstract final class AppTheme {
  static ThemeData light() => _build(AppColors.lightScheme);
  static ThemeData dark() => _build(AppColors.darkScheme);

  static ThemeData _build(ColorScheme scheme) {
    final textTheme = AppTypography.textTheme.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.brightness == Brightness.light
          ? AppColors.background
          : AppColors.darkBackground,
      textTheme: textTheme,
      fontFamily: AppTypography.fontFamily,
      fontFamilyFallback: AppTypography.fontFallback,
      appBarTheme: AppComponentThemes.appBar(scheme, textTheme),
      cardTheme: AppComponentThemes.card(scheme),
      elevatedButtonTheme: AppComponentThemes.elevatedButton(scheme),
      outlinedButtonTheme: AppComponentThemes.outlinedButton(scheme),
      textButtonTheme: AppComponentThemes.textButton(scheme),
      inputDecorationTheme: AppComponentThemes.inputDecoration(scheme),
      navigationBarTheme: AppComponentThemes.navigationBar(scheme),
      navigationRailTheme: AppComponentThemes.navigationRail(scheme),
      dialogTheme: AppComponentThemes.dialog(scheme),
      bottomSheetTheme: AppComponentThemes.bottomSheet(scheme),
      chipTheme: AppComponentThemes.chip(scheme),
      dividerTheme: AppComponentThemes.divider(scheme),
      snackBarTheme: AppComponentThemes.snackBar(scheme),
      tabBarTheme: AppComponentThemes.tabBar(scheme),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          // Subtle, consistent transitions — no animation that delays
          // important financial operations (§D animations).
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
    );
  }
}
