import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_data_table.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/investors/application/investor_providers.dart';

/// InvestorStatementPage — pick a date range, then render the API's
/// statement payload: scalar summary rows plus a debit/credit line
/// table when the payload carries a `lines` list.
class InvestorStatementPage extends ConsumerStatefulWidget {
  const InvestorStatementPage({super.key, required this.investorId});

  final int investorId;

  @override
  ConsumerState<InvestorStatementPage> createState() =>
      _InvestorStatementPageState();
}

class _InvestorStatementPageState
    extends ConsumerState<InvestorStatementPage> {
  static final _apiDate = DateFormat('yyyy-MM-dd');
  static final _moneyKey =
      RegExp(r'amount|capital|profit|balance', caseSensitive: false);

  DateTime? _from;
  DateTime? _to;

  static double? _num(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value is num) return value.toDouble();
      if (value is String) {
        final parsed = double.tryParse(value.replaceAll(',', ''));
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  static String _str(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value != null && value.toString().isNotEmpty) {
        return value.toString();
      }
    }
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statement = ref.watch(
      investorStatementProvider((
        investorId: widget.investorId,
        from: _from == null ? null : _apiDate.format(_from!),
        to: _to == null ? null : _apiDate.format(_to!),
      )),
    );

    return AppPageScaffold(
      title: 'Investor statement',
      maxWidth: 900,
      onRefresh: () async => ref.invalidate(
        investorStatementProvider((
          investorId: widget.investorId,
          from: _from == null ? null : _apiDate.format(_from!),
          to: _to == null ? null : _apiDate.format(_to!),
        )),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: AppDatePicker(
                  label: 'From',
                  value: _from,
                  lastDate: DateTime.now(),
                  onChanged: (d) => setState(() => _from = d),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: AppDatePicker(
                  label: 'To',
                  value: _to,
                  firstDate: _from,
                  lastDate: DateTime.now(),
                  onChanged: (d) => setState(() => _to = d),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxl),
          statement.when(
            loading: () => const AppLoadingState(height: 300),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 300,
              onRetry: () => ref.invalidate(
                investorStatementProvider((
                  investorId: widget.investorId,
                  from: _from == null ? null : _apiDate.format(_from!),
                  to: _to == null ? null : _apiDate.format(_to!),
                )),
              ),
            ),
            data: (payload) => _buildPayload(theme, scheme, payload),
          ),
        ],
      ),
    );
  }

  Widget _buildPayload(
    ThemeData theme,
    ColorScheme scheme,
    Map<String, dynamic> payload,
  ) {
    final summary = <MapEntry<String, dynamic>>[
      for (final entry in payload.entries)
        if (entry.key != 'lines' &&
            (entry.value is num || entry.value is String))
          entry,
    ];
    final lines = (payload['lines'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary.isNotEmpty) ...[
          const AppSectionHeader(title: 'Summary'),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              children: [
                for (final entry in summary)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.sm),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 160,
                          child: Text(
                            Formatters.titleCase(entry.key),
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            _formatValue(entry.key, entry.value),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
        const AppSectionHeader(title: 'Lines'),
        lines.isEmpty
            ? const AppEmptyState(
                title: 'No statement lines',
                height: 140,
              )
            : AppDataTable(
                columns: [
                  AppTableColumn(
                    label: 'Date',
                    value: (row) {
                      final raw =
                          _str(row, const ['date', 'transacted_at']);
                      return raw == '—' ? raw : Formatters.apiDate(raw);
                    },
                  ),
                  AppTableColumn(
                    label: 'Description',
                    flex: 2,
                    value: (row) =>
                        _str(row, const ['description', 'memo', 'notes']),
                  ),
                  AppTableColumn(
                    label: 'Debit',
                    numeric: true,
                    value: (row) =>
                        Formatters.peso(_num(row, const ['debit'])),
                  ),
                  AppTableColumn(
                    label: 'Credit',
                    numeric: true,
                    value: (row) =>
                        Formatters.peso(_num(row, const ['credit'])),
                  ),
                  AppTableColumn(
                    label: 'Balance',
                    numeric: true,
                    value: (row) => Formatters.peso(
                        _num(row, const ['balance', 'running_balance'])),
                  ),
                ],
                rows: lines,
              ),
        if (summary.isEmpty && lines.isEmpty)
          const AppEmptyState(
            title: 'Empty statement',
            message: 'The API returned no data for this range.',
            height: 200,
          ),
      ],
    );
  }

  String _formatValue(String key, dynamic value) {
    if (value is num && _moneyKey.hasMatch(key)) {
      return Formatters.peso(value);
    }
    return value.toString();
  }
}
