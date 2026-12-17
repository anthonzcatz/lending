import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';

/// Status pill — semantic colors stay consistent app-wide.
class AppStatusBadge extends StatelessWidget {
  const AppStatusBadge({super.key, required this.status, this.label});

  final String status;
  final String? label;

  Color _color(ColorScheme scheme) {
    if (scheme.brightness == Brightness.dark) {
      const darkMap = {
        'active': Color(0xFF6FCF9F),
        'paid': Color(0xFF6FCF9F),
        'settled': Color(0xFF6FCF9F),
        'approved': Color(0xFF7CC4EA),
        'disbursed': Color(0xFF7CC4EA),
        'pending': Color(0xFFE3B55B),
        'partial': Color(0xFF7CC4EA),
        'due_soon': Color(0xFFE3B55B),
        'overdue': Color(0xFFE08A8A),
        'rejected': Color(0xFFE08A8A),
        'reversed': Color(0xFFE08A8A),
        'defaulted': Color(0xFFE08A8A),
        'written_off': Color(0xFF9E9E9E),
        'voided': Color(0xFF9E9E9E),
        'blacklisted': Color(0xFFE08A8A),
        'watch': Color(0xFFE3B55B),
        'normal': Color(0xFF6FCF9F),
        'open': Color(0xFFE3B55B),
        'kept': Color(0xFF6FCF9F),
        'broken': Color(0xFFE08A8A),
      };
      return darkMap[status.toLowerCase()] ?? AppColors.darkTextSecondary;
    }
    return AppColors.statusColors[status.toLowerCase()] ??
        AppColors.textSecondary;
  }

  @override
  Widget build(BuildContext context) {
    final color = _color(Theme.of(context).colorScheme);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.xxs + 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.chipRadius,
      ),
      child: Text(
        label ?? Formatters.titleCase(status),
        style: TextStyle(
          fontFamily: 'WorkSans',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
          color: color,
        ),
      ),
    );
  }
}

/// Prominent amount display — tabular figures, optional trend.
class AppAmountDisplay extends StatelessWidget {
  const AppAmountDisplay({
    super.key,
    required this.amount,
    this.size = 22,
    this.color,
    this.compact = false,
  });

  final double amount;
  final double size;
  final Color? color;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Text(
      compact ? Formatters.pesoCompact(amount) : Formatters.peso(amount),
      style: TextStyle(
        fontFamily: 'WorkSans',
        fontSize: size,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? scheme.onSurface,
      ),
    );
  }
}
