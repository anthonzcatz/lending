import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_chart_container.dart';
import 'package:lending_app/core/widgets/app_charts.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import '../../../core/widgets/app_skeleton.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';
import 'package:lending_app/features/collections/application/collection_providers.dart';
import 'package:lending_app/shared/models/analytics.dart';

/// CollectionDashboardPage — primary destination for the Collections
/// branch: KPI cards, collection trend chart, quick links into the
/// due list / overdue accounts / payment history, and the prominent
/// "Record payment" entry point.
class CollectionDashboardPage extends ConsumerWidget {
  const CollectionDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(collectionDashboardProvider);
    final canRecordPayments =
        ref.watch(authControllerProvider).user?.can('payments.record') ?? false;
    final layout = layoutClassFor(MediaQuery.sizeOf(context).width);
    final kpiColumns = switch (layout) {
      LayoutClass.compact => 2,
      LayoutClass.medium => 4,
      LayoutClass.expanded => 4,
    };

    final compactLayout = layout == LayoutClass.compact;

    return AppPageScaffold(
      title: 'Collections',
      showBack: false,
      floatingAction: compactLayout && canRecordPayments
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Routes.recordPayment),
              icon: const Icon(Icons.add_card_outlined, size: 20),
              label: const Text('Record payment'),
            )
          : null,
      onRefresh: () async {
        ref.invalidate(collectionDashboardProvider);
        await ref.read(collectionDashboardProvider.future);
      },
      child: data.when(
        loading: () => const AppSkeletonList(count: 4),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 400,
          onRetry: () => ref.invalidate(collectionDashboardProvider),
        ),
        data: (d) => _Body(
          data: d,
          kpiColumns: kpiColumns,
          compact: layout == LayoutClass.compact,
          canRecordPayments: canRecordPayments,
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.data,
    required this.kpiColumns,
    required this.compact,
    required this.canRecordPayments,
  });

  final DashboardData data;
  final int kpiColumns;
  final bool compact;
  final bool canRecordPayments;

  KpiMetric? _kpi(List<String> keys) {
    for (final key in keys) {
      for (final kpi in data.kpis) {
        if (kpi.key == key) return kpi;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final dueToday = _kpi(const [
      'due_today',
      'due_today_amount',
      'collections_due_today',
    ]);
    final collectedToday = _kpi(const [
      'collected_today',
      'collected_today_amount',
      'collections_collected_today',
    ]);
    final overdueCount = _kpi(const [
      'overdue_count',
      'overdue_accounts',
      'overdue_accounts_count',
    ]);
    final overdueAmount = _kpi(const [
      'overdue_amount',
      'total_overdue_amount',
      'overdue_balance',
    ]);

    final cards = <(KpiMetric?, String, IconData?)>[
      (dueToday, 'Due today', Icons.today_outlined),
      (collectedToday, 'Collected today', Icons.payments_outlined),
      (overdueCount, 'Overdue accounts', Icons.warning_amber_outlined),
      (overdueAmount, 'Overdue amount', Icons.account_balance_outlined),
    ];

    // Fall back to whatever KPIs the API returned when none of the
    // collection-specific keys are present.
    if (!cards.any((c) => c.$1 != null)) {
      cards.addAll(
        data.kpis.take(4).map((k) => (k, k.label, null)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── KPI cards (§D2) ─────────────────────────────────────────
        GridView.count(
          crossAxisCount: kpiColumns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpacing.md,
          crossAxisSpacing: AppSpacing.md,
          childAspectRatio: compact ? 1.5 : 1.7,
          children: [
            for (final (kpi, label, icon) in cards)
              if (kpi != null)
                AppSummaryCard(
                  label: kpi.label.isNotEmpty ? kpi.label : label,
                  value: kpi.value,
                  delta: kpi.delta,
                  deltaPositive: kpi.deltaDirection == 'up'
                      ? true
                      : kpi.deltaDirection == 'down'
                          ? false
                          : null,
                  icon: icon,
                  compact: compact,
                  format: kpi.format,
                ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Trend chart (§D3) ───────────────────────────────────────
        if (data.charts.isNotEmpty) ...[
          AppChartContainer(
            title: data.charts.first.title.isEmpty
                ? 'Collection trend'
                : data.charts.first.title,
            isEmpty: data.charts.first.points.isEmpty,
            child: AppSeriesChart(series: data.charts.first),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],

        // ── Quick links ─────────────────────────────────────────────
        const AppSectionHeader(title: 'Collections worklist'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _QuickLink(
              icon: Icons.fact_check_outlined,
              label: 'Due list',
              onTap: () => context.push(Routes.collectionList),
            ),
            const SizedBox(width: AppSpacing.md),
            _QuickLink(
              icon: Icons.warning_amber_outlined,
              label: 'Overdue accounts',
              onTap: () => context.push(Routes.overdueAccounts),
            ),
            const SizedBox(width: AppSpacing.md),
            _QuickLink(
              icon: Icons.receipt_long_outlined,
              label: 'Payment history',
              onTap: () => context.push(Routes.paymentHistory),
            ),
            const SizedBox(width: AppSpacing.md),
            _QuickLink(
              icon: Icons.handshake_outlined,
              label: 'Promises',
              onTap: () => context.push(Routes.promiseList),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Primary action — inline on wide layouts; on compact the
        // scaffold FAB carries it so collectors never scroll for it ──
        if (!compact && canRecordPayments) ...[
          AppPrimaryButton(
            label: 'Record payment',
            icon: Icons.add_card_outlined,
            expand: true,
            onPressed: () => context.push(Routes.recordPayment),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }
}

class _QuickLink extends StatelessWidget {
  const _QuickLink({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Expanded(
      child: Material(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.lg,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              children: [
                Icon(icon, size: 22, color: scheme.primary),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
