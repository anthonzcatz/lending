import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_data_table.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/accounting/application/accounting_providers.dart';

/// GeneralLedgerPage — pick an account, then render its ledger lines
/// (date, description, debit, credit, running balance) in a table.
class GeneralLedgerPage extends ConsumerStatefulWidget {
  const GeneralLedgerPage({super.key, this.accountId});

  final int? accountId;

  @override
  ConsumerState<GeneralLedgerPage> createState() =>
      _GeneralLedgerPageState();
}

class _GeneralLedgerPageState extends ConsumerState<GeneralLedgerPage> {
  int? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.accountId;
  }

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
    final accounts = ref.watch(chartOfAccountsProvider);
    final options = accounts.value ?? const [];
    // DropdownButtonFormField asserts when value isn't among items —
    // fall back to the first account if the query-param id is absent.
    final selected =
        options.any((a) => a.id == _selected) && _selected != null
            ? _selected
            : (options.isEmpty ? null : options.first.id);

    return AppPageScaffold(
      title: 'General ledger',
      maxWidth: 1000,
      onRefresh: () async {
        if (selected != null) {
          ref.invalidate(ledgerProvider(selected));
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          accounts.when(
            loading: () => const Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.md),
              child: LinearProgressIndicator(minHeight: 2),
            ),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 120,
              onRetry: () => ref.invalidate(chartOfAccountsProvider),
            ),
            data: (list) => AppDropdown<int>(
              label: 'Account',
              value: selected,
              items: [
                for (final a in list)
                  DropdownMenuItem(
                    value: a.id,
                    child: Text('${a.code} · ${a.name}'),
                  ),
              ],
              onChanged: (v) {
                ref.read(ledgerPageProvider.notifier).state = 1;
                setState(() => _selected = v);
              },
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
          if (selected == null)
            const AppEmptyState(
              title: 'Pick an account',
              message: 'Choose an account to view its ledger lines.',
              icon: Icons.menu_book_outlined,
              height: 260,
            )
          else
            ref.watch(ledgerProvider(selected)).when(
                  loading: () => const AppLoadingState(height: 300),
                  error: (e, _) => AppErrorState(
                    message: e.toString(),
                    height: 300,
                    onRetry: () =>
                        ref.invalidate(ledgerProvider(selected)),
                  ),
                  data: (page) => page.items.isEmpty
                      ? const AppEmptyState(
                          title: 'No ledger lines',
                          height: 200,
                        )
                      : Column(
                          children: [
                            AppDataTable(
                              columns: [
                                AppTableColumn(
                                  label: 'Date',
                                  value: (row) {
                                    final raw = _str(row, const [
                                      'date',
                                      'transacted_at',
                                      'posted_at',
                                    ]);
                                    return raw == '—'
                                        ? raw
                                        : Formatters.apiDate(raw);
                                  },
                                ),
                                AppTableColumn(
                                  label: 'Description',
                                  flex: 2,
                                  value: (row) => _str(row, const [
                                    'description',
                                    'memo',
                                    'narration',
                                    'particulars',
                                  ]),
                                ),
                                AppTableColumn(
                                  label: 'Debit',
                                  numeric: true,
                                  value: (row) => Formatters.peso(
                                      _num(row, const ['debit'])),
                                ),
                                AppTableColumn(
                                  label: 'Credit',
                                  numeric: true,
                                  value: (row) => Formatters.peso(
                                      _num(row, const ['credit'])),
                                ),
                                AppTableColumn(
                                  label: 'Balance',
                                  numeric: true,
                                  value: (row) => Formatters.peso(
                                        _num(row, const [
                                          'balance',
                                          'running_balance',
                                        ]),
                                      ),
                                ),
                              ],
                              rows: page.items,
                            ),
                            AppPagination(
                              page: page.page,
                              lastPage: page.lastPage,
                              total: page.total,
                              perPage: page.perPage,
                              onPageChanged: (p) => ref
                                  .read(ledgerPageProvider.notifier)
                                  .state = p,
                            ),
                          ],
                        ),
                ),
        ],
      ),
    );
  }
}
