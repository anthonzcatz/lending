import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_cards.dart';
import '../../../core/widgets/app_chart_container.dart';
import '../../../core/widgets/app_charts.dart';
import '../../../core/widgets/app_states.dart';
import '../../../shared/models/analytics.dart';
import '../../auth/application/auth_controller.dart';
import '../application/dashboard_providers.dart';

/// HomeDashboardPage (§D1) — date range, branch & product filters,
/// refresh, KPI cards, charts, recent transactions, upcoming
/// collections and overdue accounts. All figures come from the API.
class HomeDashboardPage extends ConsumerWidget {
  const HomeDashboardPage({super.key});

  Future<void> _pickRange(BuildContext context, WidgetRef ref) async {
    final current = ref.read(dashboardFilterProvider);
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: DateTimeRange(
        start: current.from ?? DateTime(now.year, now.month, 1),
        end: current.to ?? now,
      ),
    );
    if (picked != null) {
      ref.read(dashboardFilterProvider.notifier).state =
          current.copyWith(from: () => picked.start, to: () => picked.end);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dashboardDataProvider);
    final filter = ref.watch(dashboardFilterProvider);
    final branches = ref.watch(dashboardBranchesProvider);
    final user = ref.watch(authControllerProvider).user;
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final layout = layoutClassFor(width);
    final kpiColumns = switch (layout) {
      LayoutClass.compact => 2,
      LayoutClass.medium => 3,
      LayoutClass.expanded => 4,
    };

    final rangeLabel = filter.from == null
        ? 'All time'
        : '${DateFormat('MMM d').format(filter.from!)} \u2013 ${DateFormat('MMM d, yyyy').format(filter.to ?? filter.from!)}';

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(dashboardDataProvider);
            await ref.read(dashboardDataProvider.future);
          },
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pagePadding,
                    AppSpacing.lg,
                    AppSpacing.pagePadding,
                    AppSpacing.sm,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppDimensions.wideContentMaxWidth,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Dashboard',
                                      style:
                                          theme.textTheme.headlineMedium,
                                    ),
                                    if (user != null)
                                      Text(
                                        'Welcome, ${user.name.split(' ').first}',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Notifications',
                                onPressed: () =>
                                    context.push(Routes.notifications),
                                icon: const Icon(
                                    Icons.notifications_outlined),
                              ),
                              IconButton(
                                tooltip: 'Refresh',
                                onPressed: () =>
                                    ref.invalidate(dashboardDataProvider),
                                icon: const Icon(Icons.refresh),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          // ── Filters: date range, branch, product ──
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              ActionChip(
                                avatar:
                                    const Icon(Icons.date_range, size: 16),
                                label: Text(rangeLabel),
                                onPressed: () => _pickRange(context, ref),
                              ),
                              branches.when(
                                data: (list) => PopupMenuButton<int?>(
                                  onSelected: (v) => ref
                                      .read(dashboardFilterProvider.notifier)
                                      .state = filter.copyWith(
                                      branchId: () => v),
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(
                                      value: null,
                                      child: Text('All branches'),
                                    ),
                                    for (final b in list)
                                      PopupMenuItem(
                                        value: b.id,
                                        child: Text(b.name),
                                      ),
                                  ],
                                  child: Chip(
                                    avatar: const Icon(
                                        Icons.store_outlined,
                                        size: 16),
                                    label: Text(
                                      branches.value
                                              ?.where((b) =>
                                                  b.id == filter.branchId)
                                              .firstOrNull
                                              ?.name ??
                                          'All branches',
                                    ),
                                  ),
                                ),
                                loading: () => const SizedBox.shrink(),
                                error: (_, _) => const SizedBox.shrink(),
                              ),
                              ActionChip(
                                avatar: const Icon(Icons.trending_up,
                                    size: 16),
                                label: const Text('Financial overview'),
                                onPressed: () => context
                                    .push(Routes.financialOverview),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.pagePadding,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppDimensions.wideContentMaxWidth,
                      ),
                      child: data.when(
                        loading: () =>
                            const AppLoadingState(height: 320),
                        error: (e, _) => AppErrorState(
                          message: e.toString(),
                          onRetry: () =>
                              ref.invalidate(dashboardDataProvider),
                          height: 320,
                        ),
                        data: (d) => _DashboardBody(
                          data: d,
                          kpiColumns: kpiColumns,
                          layout: layout,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({
    required this.data,
    required this.kpiColumns,
    required this.layout,
  });

  final DashboardData data;
  final int kpiColumns;
  final LayoutClass layout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          childAspectRatio: layout == LayoutClass.compact ? 1.5 : 1.7,
          children: [
            for (final kpi in data.kpis.take(8))
              AppSummaryCard(
                label: kpi.label,
                value: kpi.value,
                delta: kpi.delta,
                deltaPositive: kpi.deltaDirection == 'up'
                    ? true
                    : kpi.deltaDirection == 'down'
                        ? false
                        : null,
                compact: layout == LayoutClass.compact,
                format: kpi.format,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Charts (§D3) ────────────────────────────────────────────
        if (layout == LayoutClass.expanded)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: _trendChart(context, data),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(flex: 2, child: _portfolioChart(context, data)),
            ],
          )
        else ...[
          _trendChart(context, data),
          const SizedBox(height: AppSpacing.lg),
          _portfolioChart(context, data),
        ],
        const SizedBox(height: AppSpacing.xxl),

        // ── Lists: recent / upcoming / overdue ──────────────────────
        if (layout == LayoutClass.compact) ...[
          _itemSection(
            context,
            'Recent transactions',
            data.recentTransactions,
            onSeeAll: () => context.go(Routes.paymentHistory),
          ),
          const SizedBox(height: AppSpacing.xxl),
          _itemSection(
            context,
            'Upcoming collections',
            data.upcomingCollections,
            onSeeAll: () => context.go(Routes.collectionList),
          ),
          const SizedBox(height: AppSpacing.xxl),
          _itemSection(
            context,
            'Overdue accounts',
            data.overdueAccounts,
            onSeeAll: () => context.go(Routes.overdueAccounts),
          ),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _itemSection(
                  context,
                  'Recent transactions',
                  data.recentTransactions,
                  onSeeAll: () => context.go(Routes.paymentHistory),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: _itemSection(
                  context,
                  'Upcoming collections',
                  data.upcomingCollections,
                  onSeeAll: () => context.go(Routes.collectionList),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: _itemSection(
                  context,
                  'Overdue',
                  data.overdueAccounts,
                  onSeeAll: () => context.go(Routes.overdueAccounts),
                ),
              ),
            ],
          ),
        const SizedBox(height: AppSpacing.xxl),
        Text(
          'All figures are computed from live API data.',
          style: theme.textTheme.labelSmall,
        ),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }

  Widget _trendChart(BuildContext context, DashboardData data) {
    final series = data.chart('daily_collection_trend') ??
        data.chart('collection_trend') ??
        (data.charts.isEmpty
            ? const ChartSeries(
                key: 'none', title: 'Collection trend', type: 'line', points: [])
            : data.charts.first);
    return AppChartContainer(
      title: 'Collection trend',
      subtitle: 'Daily collections for the selected period',
      isEmpty: series.points.isEmpty,
      onTap: () => context.push(Routes.collectionAnalytics),
      child: AppLineChart(points: series.points),
    );
  }

  Widget _portfolioChart(BuildContext context, DashboardData data) {
    final series = data.chart('loan_portfolio_distribution') ??
        (data.charts.length > 1 ? data.charts[1] : null);
    return AppChartContainer(
      title: 'Portfolio distribution',
      subtitle: 'Outstanding balance by product',
      isEmpty: series == null || series.points.isEmpty,
      onTap: () => context.push(Routes.portfolioAnalytics),
      child: series == null ? null : AppDonutChart(points: series.points),
    );
  }

  Widget _itemSection(
    BuildContext context,
    String title,
    List<DashboardItem> items, {
    VoidCallback? onSeeAll,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: title,
          actionLabel: 'See all',
          onAction: onSeeAll,
        ),
        Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: items.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: Center(child: Text('Nothing to show')),
                )
              : Column(
                  children: [
                    for (final item in items.take(6)) ...[
                      _DashboardTile(item: item),
                      if (item != items.take(6).last)
                        const Divider(height: 1),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _DashboardTile extends StatelessWidget {
  const _DashboardTile({required this.item});

  final DashboardItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: item.route == null ? null : () => context.push(item.route!),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    item.subtitle.isEmpty
                        ? Formatters.date(item.date)
                        : item.subtitle,
                    style: theme.textTheme.labelMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Text(
              Formatters.peso(item.amount, showCents: false),
              style: theme.textTheme.titleSmall,
            ),
            if (item.status.isNotEmpty) ...[
              const SizedBox(width: AppSpacing.sm),
              SizedBox(
                width: 72,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _MiniStatus(status: item.status),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniStatus extends StatelessWidget {
  const _MiniStatus({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    return Text(
      Formatters.titleCase(status),
      textAlign: TextAlign.right,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelSmall,
    );
  }
}
