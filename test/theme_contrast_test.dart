import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lending_app/core/theme/app_colors.dart';
import 'package:lending_app/core/theme/app_component_themes.dart';

void main() {
  test('chip label colors meet normal-text contrast in both themes', () {
    for (final scheme in [AppColors.lightScheme, AppColors.darkScheme]) {
      final labelColor = AppComponentThemes.chip(scheme).labelStyle!.color!;
      final ratio = contrastRatio(labelColor, scheme.surfaceContainerHighest);

      expect(labelColor, scheme.onSurfaceVariant);
      expect(ratio, greaterThanOrEqualTo(4.5));
    }
  });
}

double contrastRatio(Color foreground, Color background) {
  final foregroundLuminance = foreground.computeLuminance();
  final backgroundLuminance = background.computeLuminance();
  final lighter = math.max(foregroundLuminance, backgroundLuminance);
  final darker = math.min(foregroundLuminance, backgroundLuminance);

  return (lighter + 0.05) / (darker + 0.05);
}
