import 'package:flutter/material.dart';

import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import 'app_badges.dart';
import 'app_count_up.dart';
import 'app_motion.dart';

/// Section heading with optional trailing action.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.only(bottom: AppSpacing.md),
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

/// KPI / metric card (§D2) — label, big amount, optional trend delta.
class AppSummaryCard extends StatelessWidget {
  const AppSummaryCard({
    super.key,
    required this.label,
    required this.value,
    this.delta,
    this.deltaPositive,
    this.icon,
    this.onTap,
    this.compact = false,
    this.format = 'currency',
  });

  final String label;
  final double value;
  final double? delta;
  final bool? deltaPositive;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool compact;
  final String format; // currency | number | percent

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final trendColor = deltaPositive == null
        ? scheme.onSurfaceVariant
        : (deltaPositive! ? scheme.primary : scheme.error);
    final valueStyle = TextStyle(
      fontFamily: 'WorkSans',
      fontSize: compact ? 18 : 22,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: scheme.onSurface,
    );
    return PressableScale(
      onTap: onTap,
      child: Material(
        color: scheme.surface,
        borderRadius: AppRadius.cardRadius,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: AppRadius.cardRadius,
            border: Border.all(color: scheme.outlineVariant),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (icon != null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(icon, size: 15, color: scheme.primary),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              CountUpText(
                value: value,
                format: format == 'currency'
                    ? (v) => Formatters.peso(v, showCents: !compact)
                    : format == 'percent'
                        ? Formatters.percent
                        : Formatters.number,
                style: valueStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (delta != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Icon(
                      deltaPositive == true
                          ? Icons.trending_up
                          : Icons.trending_down,
                      size: 14,
                      color: trendColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${delta! >= 0 ? '+' : ''}${delta!.toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: trendColor,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Ledger-style row: title, subtitle, right-aligned amount + status.
class AppTransactionTile extends StatelessWidget {
  const AppTransactionTile({
    super.key,
    required this.title,
    this.subtitle,
    this.amount,
    this.status,
    this.amountColor,
    this.leading,
    this.trailing,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final double? amount;
  final String? status;
  final Color? amountColor;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: AppSpacing.md),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: theme.textTheme.labelMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (amount != null)
              Text(
                Formatters.peso(amount),
                style: TextStyle(
                  fontFamily: 'WorkSans',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: amountColor ?? scheme.onSurface,
                ),
              ),
            if (status != null) ...[
              const SizedBox(width: AppSpacing.sm),
              AppStatusBadge(status: status!),
            ],
            ?trailing,
            if (onTap != null)
              Icon(
                Icons.chevron_right,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}
