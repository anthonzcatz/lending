import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/accounting/application/accounting_providers.dart';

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
        data: (expense) => Container(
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
