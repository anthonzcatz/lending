import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import 'app_states.dart';

/// Standard chart wrapper — title, optional filter action, and one of
/// loading / error / empty / chart content (§D3 requirements).
class AppChartContainer extends StatelessWidget {
  const AppChartContainer({
    super.key,
    required this.title,
    this.subtitle,
    this.height = 240,
    this.loading = false,
    this.error,
    this.onRetry,
    this.isEmpty = false,
    this.emptyMessage = 'No data for the selected filters',
    this.onTap,
    this.child,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final double height;
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;
  final bool isEmpty;
  final String emptyMessage;
  final VoidCallback? onTap;
  final Widget? child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget body;
    if (loading) {
      body = AppLoadingState(height: height);
    } else if (error != null) {
      body = AppErrorState(
        height: height,
        message: error,
        onRetry: onRetry ?? () {},
      );
    } else if (isEmpty || child == null) {
      body = AppEmptyState(
        height: height,
        title: 'No data',
        message: emptyMessage,
        icon: Icons.bar_chart_rounded,
      );
    } else {
      body = SizedBox(height: height, child: child);
    }

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.titleMedium),
                        if (subtitle != null)
                          Text(subtitle!, style: theme.textTheme.labelMedium),
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              body,
            ],
          ),
        ),
      ),
    );
  }
}
