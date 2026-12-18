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
import 'package:lending_app/features/accounting/data/accounting_repository.dart';

/// BankReconciliationPage — pick a bank account, then review its
/// statement lines with cleared status. Posting the reconciliation is
/// handled by the API.
class BankReconciliationPage extends ConsumerStatefulWidget {
  const BankReconciliationPage({super.key, this.accountId});

  final int? accountId;

  @override
  ConsumerState<BankReconciliationPage> createState() =>
      _BankReconciliationPageState();
}

class _BankReconciliationPageState
    extends ConsumerState<BankReconciliationPage> {
  int? _selected;
  final Set<int> _marking = <int>{};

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

  static bool _cleared(Map<String, dynamic> row) {
    final cleared = row['cleared'] ?? row['reconciled'];
    if (cleared is bool) return cleared;
    final status = row['status']?.toString().toLowerCase();
    return status == 'cleared' || status == 'reconciled';
  }

  Future<void> _confirmReconcile(
    Map<String, dynamic> row,
    int? bankAccountId,
  ) async {
    if (bankAccountId == null || _cleared(row)) return;
    final paymentId = row['id'];
    if (paymentId is! int || _marking.contains(paymentId)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mark payment as reconciled?'),
        content: Text(
          'Reconcile ${_str(row, const ['reference'])} for '
          '${Formatters.peso(_num(row, const ['amount']))} into this bank account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reconcile'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _marking.add(paymentId));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(accountingRepositoryProvider)
          .reconcilePayment(bankAccountId, paymentId);
      if (!mounted) return;
      ref.invalidate(reconciliationProvider(bankAccountId));
      ref.invalidate(bankAccountsProvider);
      ref.invalidate(cashPositionProvider);
      messenger.showSnackBar(
        const SnackBar(content: Text('Payment marked as reconciled.')),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Reconciliation failed: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _marking.remove(paymentId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(bankAccountsProvider);
    final options = accounts.value ?? const [];
    // DropdownButtonFormField asserts when value isn't among items —
    // fall back to the first account if the query-param id is absent.
    final selected =
        options.any((a) => a.id == _selected) && _selected != null
            ? _selected
            : (options.isEmpty ? null : options.first.id);

    return AppPageScaffold(
      title: 'Bank reconciliation',
      maxWidth: 1000,
      onRefresh: () async {
        if (selected != null) {
          ref.invalidate(reconciliationProvider(selected));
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
              onRetry: () => ref.invalidate(bankAccountsProvider),
            ),
            data: (list) => AppDropdown<int>(
              label: 'Bank account',
              value: selected,
              items: [
                for (final a in list)
                  DropdownMenuItem(
                    value: a.id,
                    child: Text(
                      '${a.bankName} · ${a.maskedAccountNo}',
                    ),
                  ),
              ],
              onChanged: (v) {
                ref.read(reconciliationPageProvider.notifier).state =
                    1;
                setState(() => _selected = v);
              },
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
          if (selected == null)
            const AppEmptyState(
              title: 'Pick a bank account',
              message:
                  'Choose an account to review its statement lines.',
              icon: Icons.fact_check_outlined,
              height: 260,
            )
          else
            ref.watch(reconciliationProvider(selected)).when(
                  loading: () => const AppLoadingState(height: 300),
                  error: (e, _) => AppErrorState(
                    message: e.toString(),
                    height: 300,
                    onRetry: () =>
                        ref.invalidate(reconciliationProvider(selected)),
                  ),
                  data: (page) => page.items.isEmpty
                      ? const AppEmptyState(
                          title: 'No statement lines',
                          height: 200,
                        )
                      : Column(
                          children: [
                            AppDataTable(
                              onRowTap: (row) => _confirmReconcile(
                                row,
                                selected,
                              ),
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
                                  label: 'Reference',
                                  value: (row) => _str(row, const [
                                    'reference',
                                    'reference_no',
                                    'ref',
                                    'check_no',
                                  ]),
                                ),
                                AppTableColumn(
                                  label: 'Description',
                                  flex: 2,
                                  value: (row) => _str(row, const [
                                    'description',
                                    'memo',
                                    'particulars',
                                  ]),
                                ),
                                AppTableColumn(
                                  label: 'Amount',
                                  numeric: true,
                                  value: (row) => Formatters.peso(
                                      _num(row, const ['amount'])),
                                ),
                                AppTableColumn(
                                  label: 'Status',
                                  value: (row) =>
                                      _cleared(row)
                                      ? 'Cleared'
                                      : _marking.contains(row['id'])
                                      ? 'Marking…'
                                      : 'Tap to reconcile',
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
                                  .read(reconciliationPageProvider
                                      .notifier)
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
