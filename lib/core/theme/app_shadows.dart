import 'package:flutter/material.dart';

/// Elevation shadows — subtle, professional depth.
abstract final class AppShadows {
  static const List<BoxShadow> none = [];

  static const List<BoxShadow> card = [
    BoxShadow(
      color: Color(0x0A1B2A3C),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> raised = [
    BoxShadow(
      color: Color(0x141B2A3C),
      blurRadius: 16,
      offset: Offset(0, 4),
    ),
  ];

  static const List<BoxShadow> overlay = [
    BoxShadow(
      color: Color(0x1F1B2A3C),
      blurRadius: 28,
      offset: Offset(0, 8),
    ),
  ];
}
