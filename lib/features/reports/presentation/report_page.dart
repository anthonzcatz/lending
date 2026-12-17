import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_data_table.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/core/pdf/pdf_branding.dart';
import 'package:lending_app/features/reports/data/report_pdf.dart';
import 'package:lending_app/features/reports/data/report_repository.dart';
import 'package:lending_app/features/settings/data/settings_repository.dart';
import 'package:printing/printing.dart';

/// ReportPage — reusable report runner. Date range + run button,
/// summary cards, dynamic data table built from row keys and
/// pagination. Rows are generic maps — each report type returns its
/// own columns.
class ReportPage extends ConsumerStatefulWidget {
  const ReportPage({super.key, required this.type, required this.title});

  /// loans | collections | investors | financial | profitability
  final String type;
  final String title;

  @override
  ConsumerState<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends ConsumerState<ReportPage> {
  static const _moneyWords = [
    'total',
    'amount',
    'collected',
    'outstanding',
    'income',
    'profit',
    'principal',
    'interest',
  ];

  static final _iso = DateFormat('yyyy-MM-dd');

  DateTime? _from;
  DateTime? _to;
  int _page = 1;
  bool _loading = false;
  String? _error;
  Map<String, dynamic>? _payload;
  bool _exporting = false;

  bool _moneyLabel(String label) {
    final lower = label.toLowerCase();
    return _moneyWords.any(lower.contains);
  }

  String _formatValue(String label, dynamic value) {
    if (value == null) return '—';
    if (value is num) {
      if (_moneyLabel(label)) return Formatters.peso(value);
      return value == value.roundToDouble()
          ? Formatters.number(value)
          : Formatters.decimal(value);
    }
    if (value is bool) return value ? 'Yes' : 'No';
    return Formatters.auto(value);
  }

  Future<void> _run(int page) async {
    setState(() {
      _loading = true;
      _error = null;
      _page = page;
    });
    try {
      final payload = await ref.read(reportRepositoryProvider).run(
            widget.type,
            from: _from == null ? null : _iso.format(_from!),
            to: _to == null ? null : _iso.format(_to!),
            page: page,
          );
      if (mounted) setState(() => _payload = payload);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(reportRepositoryProvider);

    return AppPageScaffold(
      title: widget.title,
      actions: [
        IconButton(
          tooltip: 'Export PDF',
          icon: const Icon(Icons.download_outlined),
          onPressed:
              _payload == null || _exporting ? null : _export,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: AppDatePicker(
                  label: 'From',
                  value: _from,
                  onChanged: (d) => setState(() => _from = d),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: AppDatePicker(
                  label: 'To',
                  value: _to,
                  onChanged: (d) => setState(() => _to = d),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          AppPrimaryButton(
            label: 'Run report',
            icon: Icons.play_arrow_outlined,
            loading: _loading,
            onPressed: _loading ? null : () => _run(1),
          ),
          const SizedBox(height: AppSpacing.xxl),
          if (_loading && _payload == null)
            const AppLoadingState(height: 300)
          else if (_error != null && _payload == null)
            AppErrorState(
              message: _error,
              height: 300,
              onRetry: () => _run(_page),
            )
          else if (_payload == null)
            const AppEmptyState(
              title: 'Run the report or adjust filters',
              icon: Icons.assessment_outlined,
              height: 300,
            )
          else
            _results(context, repo, _payload!),
        ],
      ),
    );
  }

  /// Exports the full report — every page, not just the one on
  /// screen — as a branded PDF, then offers print or share.
  Future<void> _export() async {
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final repo = ref.read(reportRepositoryProvider);
      final iso = _iso;

      // Collect rows across all pages (capped to keep memory sane).
      final allRows = <Map<String, dynamic>>[];
      var summaryRows = <Map<String, dynamic>>[];
      var page = 1;
      while (true) {
        final payload = await repo.run(
          widget.type,
          from: _from == null ? null : iso.format(_from!),
          to: _to == null ? null : iso.format(_to!),
          page: page,
        );
        if (page == 1) summaryRows = repo.summaryOf(payload);
        final rows = repo.rowsOf(payload);
        allRows.addAll(rows.items);
        if (page >= rows.lastPage || allRows.length >= 500) break;
        page++;
      }

      final branding = await PdfBranding.load(
        ref.read(settingsRepositoryProvider),
      );

      final rangeLabel = (_from == null && _to == null)
          ? 'All dates'
          : 'From ${_from == null ? 'start' : iso.format(_from!)}'
              ' to ${_to == null ? 'today' : iso.format(_to!)}';

      final bytes = await buildReportPdf(
        branding: branding,
        title: widget.title,
        dateRangeLabel: rangeLabel,
        summary: summaryRows,
        rows: allRows,
        formatValue: _formatValue,
      );

      if (!mounted) return;
      final action = await showModalBottomSheet<String>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.print_outlined),
                title: const Text('Print'),
                subtitle: const Text('Open the system print preview'),
                onTap: () => Navigator.of(sheetContext).pop('print'),
              ),
              ListTile(
                leading: const Icon(Icons.share_outlined),
                title: const Text('Share PDF'),
                subtitle: const Text('Send or save the file'),
                onTap: () => Navigator.of(sheetContext).pop('share'),
              ),
            ],
          ),
        ),
      );

      if (action == 'print') {
        await Printing.layoutPdf(
          name: widget.title,
          onLayout: (_) async => bytes,
        );
      } else if (action == 'share') {
        await Printing.sharePdf(
          bytes: bytes,
          filename:
              '${widget.type}-report-${DateTime.now().millisecondsSinceEpoch}.pdf',
        );
      }
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Export failed — please try again')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _results(
    BuildContext context,
    ReportRepository repo,
    Map<String, dynamic> payload,
  ) {
    final theme = Theme.of(context);
    final summary = repo.summaryOf(payload);
    final rows = repo.rowsOf(payload);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_error != null) ...[
          Text(
            _error!,
            style: TextStyle(color: theme.colorScheme.error),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (summary.isNotEmpty) ...[
          SizedBox(
            height: 108,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: summary.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: AppSpacing.md),
              itemBuilder: (context, i) {
                final label = summary[i]['label']?.toString() ?? '';
                return _SummaryCard(
                  label: Formatters.titleCase(label),
                  value: _formatValue(label, summary[i]['value']),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
        if (rows.items.isEmpty)
          const AppEmptyState(
            title: 'Run the report or adjust filters',
            message: 'The report returned no rows.',
            icon: Icons.assessment_outlined,
            height: 240,
          )
        else ...[
          AppDataTable(
            columns: [
              for (final key in rows.items.first.keys)
                AppTableColumn(
                  label: Formatters.titleCase(key),
                  numeric:
                      rows.items.any((r) => r[key] is num),
                  value: (row) => _formatValue(key, row[key]),
                ),
            ],
            rows: rows.items,
          ),
          AppPagination(
            page: rows.page,
            lastPage: rows.lastPage,
            total: rows.total,
            perPage: rows.perPage,
            onPageChanged: _run,
          ),
        ],
      ],
    );
  }
}

/// Small KPI-style card for one summary entry.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: 190,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'WorkSans',
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
