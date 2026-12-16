import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/accounting/application/accounting_providers.dart';
import 'package:lending_app/features/accounting/data/accounting_repository.dart';

/// ExpenseDetailPage — read-only view of a recorded expense.
class ExpenseDetailPage extends ConsumerWidget {
  const ExpenseDetailPage({super.key, required this.expenseId});

  final int expenseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(expenseDetailProvider(expenseId));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AppPageScaffold(
      title: 'Expense',
      maxWidth: 720,
      onRefresh: () async =>
          ref.invalidate(expenseDetailProvider(expenseId)),
      child: detail.when(
        loading: () => const AppLoadingState(height: 400),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 400,
          onRetry: () =>
              ref.invalidate(expenseDetailProvider(expenseId)),
        ),
        data: (expense) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          expense.description.isEmpty
                              ? Formatters.titleCase(expense.category)
                              : expense.description,
                          style: theme.textTheme.headlineSmall,
                        ),
                        Text(
                          'Expense #${expense.id}',
                          style: theme.textTheme.labelMedium,
                        ),
                      ],
                    ),
                  ),
                  AppStatusBadge(status: expense.status),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              const Divider(height: 1),
              _row(context, 'Category',
                  Formatters.titleCase(expense.category)),
              _row(
                context,
                'Amount',
                Formatters.peso(expense.amount),
                emphasize: true,
              ),
              _row(context, 'Date', Formatters.date(expense.date)),
              _row(context, 'Vendor', expense.vendor ?? '—'),
              _row(
                context,
                'Description',
                expense.description.isEmpty
                    ? '—'
                    : expense.description,
              ),
              _row(
                context,
                'Recorded by',
                expense.recordedBy.isEmpty
                    ? '—'
                    : expense.recordedBy,
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    SizedBox(
                      width: 140,
                      child: Text('Status',
                          style: theme.textTheme.labelMedium),
                    ),
                    AppStatusBadge(status: expense.status),
                  ],
                ),
              ),
            ],
          ),
            ),
            if (expense.status == 'posted') ...[
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: scheme.error,
                  side: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
                ),
                onPressed: () async {
                  final voided = await showDialog<bool>(
                    context: context,
                    builder: (_) => _VoidExpenseDialog(expenseId: expense.id),
                  );
                  if (voided == true) {
                    ref.invalidate(expenseDetailProvider(expenseId));
                    ref.invalidate(expenseListProvider);
                  }
                },
                icon: const Icon(Icons.cancel_outlined, size: 18),
                label: const Text('Void expense'),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Voiding returns the amount to cash through a reversing '
                'journal entry. The record stays for audit.',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value,
      {bool emphasize = false}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(label, style: theme.textTheme.labelMedium),
          ),
          Expanded(
            child: Text(
              value,
              style: emphasize
                  ? theme.textTheme.titleMedium
                  : theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

/// Reason-required void confirmation — the reason lands in the
/// reversing journal entry's description and the audit log.
class _VoidExpenseDialog extends ConsumerStatefulWidget {
  const _VoidExpenseDialog({required this.expenseId});

  final int expenseId;

  @override
  ConsumerState<_VoidExpenseDialog> createState() =>
      _VoidExpenseDialogState();
}

class _VoidExpenseDialogState extends ConsumerState<_VoidExpenseDialog> {
  final _reason = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _void() async {
    if (_reason.text.trim().length < 3) {
      setState(() => _error = 'A short reason is required.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(accountingRepositoryProvider)
          .voidExpense(widget.expenseId, _reason.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Void expense'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'The amount returns to cash and the expense drops out of '
              'all totals. This cannot be undone.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _reason,
              decoration: const InputDecoration(
                labelText: 'Reason',
                hintText: 'e.g. Duplicate entry',
              ),
              autofocus: true,
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                _error!,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
          ),
          onPressed: _saving ? null : _void,
          child: Text(_saving ? 'Voiding…' : 'Void'),
        ),
      ],
    );
  }
}
