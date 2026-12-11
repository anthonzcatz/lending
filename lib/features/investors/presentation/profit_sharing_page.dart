import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/investors/application/investor_providers.dart';
import 'package:lending_app/shared/models/investor.dart';

/// ProfitSharingPage — explains how distributable profit is split and
/// visualizes each investor's share percentage as a progress bar.
class ProfitSharingPage extends ConsumerWidget {
  const ProfitSharingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final list = ref.watch(investorListProvider);

    return AppPageScaffold(
      title: 'Profit sharing',
      maxWidth: 860,
      onRefresh: () async {
        ref.invalidate(investorListProvider);
        await ref.read(investorListProvider.future);
      },
      actions: [
        TextButton.icon(
          onPressed: () => context.push(Routes.profitAllocation),
          icon: const Icon(Icons.calculate_outlined, size: 18),
          label: const Text('Allocation'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Explanation card ──────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.pie_chart_outline,
                    size: 22, color: scheme.primary),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'Distributable profit is split among investors in '
                    'proportion to their share percentage. Shares below '
                    'are read from live investor records.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),

          list.when(
            loading: () => const AppLoadingState(height: 300),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 300,
              onRetry: () => ref.invalidate(investorListProvider),
            ),
            data: (page) => page.items.isEmpty
                ? const AppEmptyState(
                    title: 'No investors yet',
                    message:
                        'Share percentages appear once investors exist.',
                    icon: Icons.pie_chart_outline,
                    height: 260,
                  )
                : Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Column(
                      children: [
                        for (final investor in page.items) ...[
                          _ShareRow(investor: investor),
                          if (investor != page.items.last)
                            const SizedBox(height: AppSpacing.lg),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ShareRow extends StatelessWidget {
  const _ShareRow({required this.investor});

  final Investor investor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // share_percent is a 0–100 percentage; tolerate 0–1 fractions.
    final pct = investor.sharePercent > 1
        ? investor.sharePercent
        : investor.sharePercent * 100;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                investor.name,
                style: theme.textTheme.titleSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '${pct.toStringAsFixed(1)}%',
              style: theme.textTheme.titleSmall,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: (pct / 100).clamp(0.0, 1.0),
            minHeight: 6,
            backgroundColor: scheme.surfaceContainerHighest,
            color: scheme.primary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Capital ${Formatters.peso(investor.totalCapital, showCents: false)}',
          style: theme.textTheme.labelMedium,
        ),
      ],
    );
  }
}
