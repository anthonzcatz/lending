import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/widgets/app_chart_container.dart';
import 'package:lending_app/core/widgets/app_charts.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/features/analytics/data/analytics_repository.dart';
import 'package:lending_app/shared/models/analytics.dart';

/// Date-range chip selection shared by every chart on this page.
final _rangeDaysProvider = StateProvider.autoDispose<int>((ref) => 30);

final _chartProvider =
    FutureProvider.autoDispose.family<ChartSeries, String>((ref, key) {
  final days = ref.watch(_rangeDaysProvider);
  final now = DateTime.now();
  final from = DateTime(now.year, now.month, now.day - days);
  final fmt = DateFormat('yyyy-MM-dd');
  return ref.watch(analyticsRepositoryProvider).chart(
        key,
        from: fmt.format(from),
        to: fmt.format(now),
      );
});

/// CollectionAnalyticsPage — collection trends, payment performance
/// and collector performance charts over the selected range.
class CollectionAnalyticsPage extends ConsumerWidget {
  const CollectionAnalyticsPage({super.key});

  static const _charts = [
    ('daily_collection_trend', 'Daily collection trend'),
    ('weekly_collection_trend', 'Weekly collection trend'),
    ('monthly_collection_trend', 'Monthly collection trend'),
    ('payment_performance', 'Payment performance'),
    ('collector_performance', 'Collector performance'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = ref.watch(_rangeDaysProvider);

    return AppPageScaffold(
      title: 'Collection analytics',
      onRefresh: () async => ref.invalidate(_chartProvider),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final option in const [7, 30, 90])
                ChoiceChip(
                  label: Text('Last $option days'),
                  selected: days == option,
                  onSelected: (selected) {
                    if (selected) {
                      ref.read(_rangeDaysProvider.notifier).state = option;
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoColumns = constraints.maxWidth >= 640;
              final width = twoColumns
                  ? (constraints.maxWidth - AppSpacing.lg) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.lg,
                children: [
                  for (final (key, title) in _charts)
                    SizedBox(
                      width: width,
                      child: _ChartCard(
                        chartKey: key,
                        fallbackTitle: title,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends ConsumerWidget {
  const _ChartCard({required this.chartKey, required this.fallbackTitle});

  final String chartKey;
  final String fallbackTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chart = ref.watch(_chartProvider(chartKey));
    return chart.when(
      loading: () => AppChartContainer(title: fallbackTitle, loading: true),
      error: (e, _) => AppChartContainer(
        title: fallbackTitle,
        error: e.toString(),
        onRetry: () => ref.invalidate(_chartProvider(chartKey)),
      ),
      data: (series) => AppChartContainer(
        title: series.title.isEmpty ? fallbackTitle : series.title,
        isEmpty: series.points.isEmpty,
        child: AppSeriesChart(series: series),
      ),
    );
  }
}
