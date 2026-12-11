import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/investors/application/investor_providers.dart';

/// ProfitAllocationPage — preview of how a period's distributable
/// profit would be allocated across investors before posting.
class ProfitAllocationPage extends ConsumerStatefulWidget {
  const ProfitAllocationPage({super.key});

  @override
  ConsumerState<ProfitAllocationPage> createState() =>
      _ProfitAllocationPageState();
}

class _ProfitAllocationPageState
    extends ConsumerState<ProfitAllocationPage> {
  static final _periodFormat = DateFormat('yyyy-MM');

  late String _period;
  late final List<String> _periods;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _period = _periodFormat.format(now);
    _periods = [
      for (var i = 0; i < 12; i++)
        _periodFormat.format(DateTime(now.year, now.month - i)),
    ];
  }

  static List<Map<String, dynamic>> _rows(Map<String, dynamic> payload) {
    for (final key in const [
      'allocations',
      'rows',
      'items',
      'investors',
      'data',
    ]) {
      final value = payload[key];
      if (value is List) {
        return value
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }
    return const [];
  }

  static double? _total(Map<String, dynamic> payload) {
    for (final key in const ['total_profit', 'total', 'profit']) {
      final value = payload[key];
      if (value is num) return value.toDouble();
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final preview = ref.watch(allocationPreviewProvider(_period));

    return AppPageScaffold(
      title: 'Profit allocation',
      maxWidth: 860,
      onRefresh: () async =>
          ref.invalidate(allocationPreviewProvider(_period)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppDropdown<String>(
            label: 'Period',
            value: _period,
            items: [
              for (final p in _periods)
                DropdownMenuItem(value: p, child: Text(p)),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _period = v);
            },
          ),
          const SizedBox(height: AppSpacing.xxl),
          preview.when(
            loading: () => const AppLoadingState(height: 300),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 300,
              onRetry: () =>
                  ref.invalidate(allocationPreviewProvider(_period)),
            ),
            data: (payload) {
              final rows = _rows(payload);
              final total = _total(payload);
              if (rows.isEmpty) {
                return const AppEmptyState(
                  title: 'No allocation for this period',
                  message:
                      'Pick another month or record profit first.',
                  icon: Icons.calculate_outlined,
                  height: 260,
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (total != null) ...[
                    AppSummaryCard(
                      label: 'Distributable profit · $_period',
                      value: total,
                      icon: Icons.account_balance_wallet_outlined,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  const AppSectionHeader(title: 'Per-investor allocation'),
                  Container(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Column(
                      children: [
                        for (final row in rows)
                          _AllocationRow(row: row, theme: theme),
                      ],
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

class _AllocationRow extends StatelessWidget {
  const _AllocationRow({required this.row, required this.theme});

  final Map<String, dynamic> row;
  final ThemeData theme;

  static double _num(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value is num) return value.toDouble();
      if (value is String) {
        final parsed = double.tryParse(value.replaceAll(',', ''));
        if (parsed != null) return parsed;
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final name = (row['investor_name'] ?? row['name'] ?? '—').toString();
    final share = _num(row, const ['share_percent', 'share', 'percent']);
    final amount =
        _num(row, const ['amount', 'allocated_amount', 'allocation']);
    return Padding(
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
                  name,
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${share.toStringAsFixed(1)}% share',
                  style: theme.textTheme.labelMedium,
                ),
              ],
            ),
          ),
          Text(
            Formatters.peso(amount),
            style: theme.textTheme.titleSmall,
          ),
        ],
      ),
    );
  }
}
