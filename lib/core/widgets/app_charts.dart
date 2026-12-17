import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../shared/models/analytics.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';

/// Line/area trend chart (collection trends, payment performance).
class AppLineChart extends StatelessWidget {
  const AppLineChart({
    super.key,
    required this.points,
    this.color,
    this.fill = true,
    this.formatY,
  });

  final List<ChartPoint> points;
  final Color? color;
  final bool fill;
  final String Function(double)? formatY;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = this.color ?? AppColors.chartSeriesPrimary(scheme.brightness);
    final maxY =
        points.fold<double>(0, (m, p) => p.value > m ? p.value : m) * 1.15;
    return LineChart(
      LineChartData(
        minY: 0,
        maxY: maxY <= 0 ? 1 : maxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: (maxY <= 0 ? 1 : maxY) / 4,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: scheme.outlineVariant, strokeWidth: 0.5),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              interval: (points.length / 5).ceilToDouble().clamp(1, 9999),
              getTitlesWidget: (value, _) {
                final i = value.toInt();
                if (i < 0 || i >= points.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    Formatters.auto(points[i].label),
                    style: TextStyle(
                      fontSize: 10,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              interval: (maxY <= 0 ? 1 : maxY) / 4,
              getTitlesWidget: (value, _) => Text(
                (formatY ?? Formatters.pesoCompact)(value),
                style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
              ),
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => [
              for (final spot in spots)
                LineTooltipItem(
                  '${Formatters.auto(points[spot.x.toInt()].label)}\n${Formatters.peso(spot.y)}',
                  TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onInverseSurface,
                  ),
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [
              for (var i = 0; i < points.length; i++)
                FlSpot(i.toDouble(), points[i].value),
            ],
            isCurved: true,
            curveSmoothness: 0.25,
            color: color,
            barWidth: 2.5,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: fill,
              color: color.withValues(alpha: 0.12),
            ),
          ),
        ],
      ),
      duration: const Duration(milliseconds: 300),
    );
  }
}

/// Two-series bar chart (e.g. income vs expenses, principal vs interest).
class AppBarChart extends StatelessWidget {
  const AppBarChart({
    super.key,
    required this.points,
    this.color,
    this.color2,
    this.formatY,
  });

  final List<ChartPoint> points;
  final Color? color;
  final Color? color2;
  final String Function(double)? formatY;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = this.color ?? AppColors.chartSeriesPrimary(scheme.brightness);
    final color2 =
        this.color2 ?? AppColors.chartSeriesSecondary(scheme.brightness);
    final hasSecond = points.any((p) => p.value2 != null);
    final maxY =
        points.fold<double>(0, (m, p) {
          final v2 = p.value2 ?? 0;
          final v = p.value > v2 ? p.value : v2;
          return v > m ? v : m;
        }) *
        1.2;
    return BarChart(
      BarChartData(
        minY: 0,
        maxY: maxY <= 0 ? 1 : maxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: (maxY <= 0 ? 1 : maxY) / 4,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: scheme.outlineVariant, strokeWidth: 0.5),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              getTitlesWidget: (value, _) {
                final i = value.toInt();
                if (i < 0 || i >= points.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    Formatters.auto(points[i].label),
                    style: TextStyle(
                      fontSize: 10,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              interval: (maxY <= 0 ? 1 : maxY) / 4,
              getTitlesWidget: (value, _) => Text(
                (formatY ?? Formatters.pesoCompact)(value),
                style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
              ),
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, _, rod, _) {
              final p = points[group.x.toInt()];
              final parts = <String>[
                Formatters.auto(p.label),
                Formatters.peso(p.value),
              ];
              if (p.value2 != null) parts.add(Formatters.peso(p.value2));
              return BarTooltipItem(
                parts.join('\n'),
                TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.onInverseSurface,
                ),
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < points.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 4,
              barRods: [
                BarChartRodData(
                  toY: points[i].value,
                  color: color,
                  width: hasSecond ? 9 : 16,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
                if (points[i].value2 != null)
                  BarChartRodData(
                    toY: points[i].value2!,
                    color: color2,
                    width: 9,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4),
                    ),
                  ),
              ],
            ),
        ],
      ),
      duration: const Duration(milliseconds: 300),
    );
  }
}

/// Donut chart for distributions (portfolio, investor capital).
class AppDonutChart extends StatelessWidget {
  const AppDonutChart({super.key, required this.points, this.size = 200});

  final List<ChartPoint> points;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = points.fold<double>(0, (sum, p) => sum + p.value);
    return Row(
      children: [
        SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: size * 0.32,
                  sections: [
                    for (var i = 0; i < points.length; i++)
                      PieChartSectionData(
                        value: points[i].value,
                        color: AppColors.chartPaletteFor(
                          scheme.brightness,
                        )[i % 8],
                        radius: size * 0.16,
                        title: '',
                      ),
                  ],
                  pieTouchData: PieTouchData(touchCallback: (event, _) {}),
                ),
                duration: const Duration(milliseconds: 300),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Total', style: theme.textTheme.labelSmall),
                  Text(
                    Formatters.pesoCompact(total),
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < points.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.chartPaletteFor(
                            scheme.brightness,
                          )[i % 8],
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          Formatters.auto(points[i].label),
                          style: theme.textTheme.labelMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        total <= 0
                            ? '0%'
                            : '${(points[i].value / total * 100).toStringAsFixed(0)}%',
                        style: theme.textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Renders a [ChartSeries] by its declared type.
class AppSeriesChart extends StatelessWidget {
  const AppSeriesChart({super.key, required this.series, this.height = 240});

  final ChartSeries series;
  final double height;

  @override
  Widget build(BuildContext context) {
    final Widget chart = switch (series.type) {
      'bar' => AppBarChart(points: series.points),
      'pie' || 'donut' => AppDonutChart(points: series.points),
      _ => AppLineChart(points: series.points),
    };
    return SizedBox(height: height, child: chart);
  }
}
