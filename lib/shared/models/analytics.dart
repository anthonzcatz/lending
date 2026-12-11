/// Named KPI metric returned by the analytics endpoint (§D2).
class KpiMetric {
  const KpiMetric({
    required this.key,
    required this.label,
    required this.value,
    this.delta,
    this.deltaDirection = 'flat',
    this.format = 'currency',
  });

  factory KpiMetric.fromJson(Map<String, dynamic> json) => KpiMetric(
        key: json['key'] as String? ?? '',
        label: json['label'] as String? ?? '',
        value: (json['value'] as num?)?.toDouble() ?? 0,
        delta: (json['delta'] as num?)?.toDouble(),
        deltaDirection: json['delta_direction'] as String? ?? 'flat',
        format: json['format'] as String? ?? 'currency',
      );

  final String key;
  final String label;
  final double value;
  final double? delta;
  final String deltaDirection; // up | down | flat
  final String format; // currency | number | percent
}

/// A single data point in a chart series.
class ChartPoint {
  const ChartPoint({required this.label, required this.value, this.value2});

  factory ChartPoint.fromJson(Map<String, dynamic> json) => ChartPoint(
        label: json['label'] as String? ?? '',
        value: (json['value'] as num?)?.toDouble() ?? 0,
        value2: (json['value2'] as num?)?.toDouble(),
      );

  final String label;
  final double value;
  final double? value2;
}

/// Named chart dataset (e.g. "daily_collection_trend").
class ChartSeries {
  const ChartSeries({
    required this.key,
    required this.title,
    required this.type,
    required this.points,
    this.unit = 'currency',
  });

  factory ChartSeries.fromJson(Map<String, dynamic> json) => ChartSeries(
        key: json['key'] as String? ?? '',
        title: json['title'] as String? ?? '',
        type: json['type'] as String? ?? 'line',
        points: (json['points'] as List? ?? const [])
            .map((e) => ChartPoint.fromJson(e as Map<String, dynamic>))
            .toList(),
        unit: json['unit'] as String? ?? 'currency',
      );

  final String key;
  final String title;
  final String type; // line | bar | pie
  final List<ChartPoint> points;
  final String unit;
}

/// Row in "recent transactions" / "upcoming collections" dashboard lists.
class DashboardItem {
  const DashboardItem({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.amount = 0,
    this.status = '',
    this.date,
    this.route,
  });

  factory DashboardItem.fromJson(Map<String, dynamic> json) => DashboardItem(
        id: (json['id'] as num?)?.toInt() ?? 0,
        title: json['title'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        status: json['status'] as String? ?? '',
        date: DateTime.tryParse(json['date'] as String? ?? '')?.toLocal(),
        route: json['route'] as String?,
      );

  final int id;
  final String title;
  final String subtitle;
  final double amount;
  final String status;
  final DateTime? date;
  final String? route;
}

/// Full dashboard payload from GET /analytics/dashboard.
class DashboardData {
  const DashboardData({
    required this.kpis,
    required this.charts,
    required this.recentTransactions,
    required this.upcomingCollections,
    required this.overdueAccounts,
  });

  factory DashboardData.fromJson(Map<String, dynamic> json) => DashboardData(
        kpis: (json['kpis'] as List? ?? const [])
            .map((e) => KpiMetric.fromJson(e as Map<String, dynamic>))
            .toList(),
        charts: (json['charts'] as List? ?? const [])
            .map((e) => ChartSeries.fromJson(e as Map<String, dynamic>))
            .toList(),
        recentTransactions: (json['recent_transactions'] as List? ?? const [])
            .map((e) => DashboardItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        upcomingCollections: (json['upcoming_collections'] as List? ?? const [])
            .map((e) => DashboardItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        overdueAccounts: (json['overdue_accounts'] as List? ?? const [])
            .map((e) => DashboardItem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  final List<KpiMetric> kpis;
  final List<ChartSeries> charts;
  final List<DashboardItem> recentTransactions;
  final List<DashboardItem> upcomingCollections;
  final List<DashboardItem> overdueAccounts;

  ChartSeries? chart(String key) {
    for (final c in charts) {
      if (c.key == key) return c;
    }
    return null;
  }
}
