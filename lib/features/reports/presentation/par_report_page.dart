import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_skeleton.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/reports/data/report_repository.dart';

final _parProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.watch(reportRepositoryProvider).run('par');
});

/// ParReportPage — Portfolio at Risk, the standard lending-industry
/// health metric. PAR30/60/90 ratios, aging bucket breakdown, and
/// the loan-level detail rows sorted worst-first.
class ParReportPage extends ConsumerWidget {
  const ParReportPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(_parProvider);

    return AppPageScaffold(
      title: 'Portfolio at Risk',
      maxWidth: 900,
      onRefresh: () async {
        ref.invalidate(_parProvider);
        await ref.read(_parProvider.future);
      },
      child: report.when(
        loading: () => const AppSkeletonDashboard(),
        error: (e, _) => AppErrorState(
          message: e is ApiException ? e.message : e.toString(),
          height: 400,
          onRetry: () => ref.invalidate(_parProvider),
        ),
        data: (payload) => _Body(payload: payload),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.payload});

  final Map<String, dynamic> payload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = Map<String, dynamic>.from(payload['summary'] as Map? ?? {});
    final buckets = (payload['buckets'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final rows =
        (payload['rows'] as List? ?? const []).cast<Map<String, dynamic>>();

    final total = (summary['Total outstanding principal'] as num?)?.toDouble() ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── PAR ratio cards ───────────────────────────────────────
        Row(
          children: [
            _ParCard(
              label: 'PAR 30',
              ratio: (summary['PAR 30 %'] as num?)?.toDouble() ?? 0,
              amount: (summary['PAR 30'] as num?)?.toDouble() ?? 0,
            ),
            const SizedBox(width: AppSpacing.md),
            _ParCard(
              label: 'PAR 60',
              ratio: (summary['PAR 60 %'] as num?)?.toDouble() ?? 0,
              amount: (summary['PAR 60'] as num?)?.toDouble() ?? 0,
            ),
            const SizedBox(width: AppSpacing.md),
            _ParCard(
              label: 'PAR 90',
              ratio: (summary['PAR 90 %'] as num?)?.toDouble() ?? 0,
              amount: (summary['PAR 90'] as num?)?.toDouble() ?? 0,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Total outstanding principal: ${Formatters.peso(total)}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Aging buckets ─────────────────────────────────────────
        Text('Aging breakdown', style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpacing.md),
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              for (final bucket in buckets)
                _BucketRow(
                  label: bucket['bucket'] as String? ?? '',
                  principal: (bucket['principal'] as num?)?.toDouble() ?? 0,
                  total: total,
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Loan rows ─────────────────────────────────────────────
        Text('At-risk loans', style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpacing.md),
        if (rows.isEmpty)
          const AppEmptyState(
            title: 'No active or overdue loans',
            icon: Icons.verified_outlined,
            height: 160,
          )
        else
          Container(
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  _loanRow(context, rows[i]),
                  if (i < rows.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }

  Widget _loanRow(BuildContext context, Map<String, dynamic> row) {
    final theme = Theme.of(context);
    final dpd = (row['days_past_due'] as num?)?.toInt() ?? 0;
    return ListTile(
      title: Text(
        row['borrower'] as String? ?? '',
        style: theme.textTheme.bodyMedium,
      ),
      subtitle: Text(
        '${row['loan_no']} · ${row['bucket']}',
        style: theme.textTheme.bodySmall,
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            Formatters.peso((row['outstanding_principal'] as num?)?.toDouble() ?? 0),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            dpd == 0 ? 'current' : '$dpd d past due',
            style: theme.textTheme.labelSmall?.copyWith(
              color: dpd >= 30 ? theme.colorScheme.error : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _ParCard extends StatelessWidget {
  const _ParCard({
    required this.label,
    required this.ratio,
    required this.amount,
  });

  final String label;
  final double ratio;
  final double amount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Industry rule of thumb: PAR30 above 5% needs attention, above
    // 10% is critical.
    final severity = ratio > 10
        ? scheme.error
        : ratio > 5
            ? const Color(0xFFE3B55B)
            : const Color(0xFF6FCF9F);

    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.labelMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${ratio.toStringAsFixed(1)}%',
              style: theme.textTheme.headlineSmall?.copyWith(
                color: severity,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              Formatters.pesoCompact(amount),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _BucketRow extends StatelessWidget {
  const _BucketRow({
    required this.label,
    required this.principal,
    required this.total,
  });

  final String label;
  final double principal;
  final double total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final share = total <= 0 ? 0.0 : principal / total;
    final color = switch (label) {
      'current' => const Color(0xFF6FCF9F),
      '1-30' => const Color(0xFFE3B55B),
      '31-60' => const Color(0xFFE0975B),
      '61-90' => const Color(0xFFE08A8A),
      _ => scheme.error,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(label, style: theme.textTheme.labelMedium),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: share.clamp(0, 1),
                minHeight: 10,
                backgroundColor: scheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          SizedBox(
            width: 110,
            child: Text(
              Formatters.pesoCompact(principal),
              textAlign: TextAlign.end,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
