import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/shared/models/loan.dart';

/// LoanSchedulePage — full amortization schedule for a loan.
/// Overdue installments are tinted with the scheme's error container.
class LoanSchedulePage extends ConsumerWidget {
  const LoanSchedulePage({super.key, required this.loanId});

  final int loanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schedule = ref.watch(loanScheduleProvider(loanId));
    return AppPageScaffold(
      title: 'Loan schedule',
      maxWidth: 860,
      onRefresh: () async =>
          ref.invalidate(loanScheduleProvider(loanId)),
      child: schedule.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () => ref.invalidate(loanScheduleProvider(loanId)),
        ),
        data: (rows) => rows.isEmpty
            ? const AppEmptyState(
                title: 'No schedule yet',
                message:
                    'Installments appear once the loan is disbursed.',
                icon: Icons.event_busy_outlined,
                height: 300,
              )
            : _Body(rows: rows),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.rows});

  final List<LoanSchedule> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final totalDue =
        rows.fold<double>(0, (sum, r) => sum + r.amountDue);
    final totalPaid =
        rows.fold<double>(0, (sum, r) => sum + r.amountPaid);
    final totalBalance =
        rows.fold<double>(0, (sum, r) => sum + r.balance);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Schedule summary ────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              _row(context, 'Installments', '${rows.length}'),
              _row(context, 'Total due', Formatters.peso(totalDue)),
              _row(context, 'Total paid', Formatters.peso(totalPaid)),
              _row(
                context,
                'Remaining balance',
                Formatters.peso(totalBalance),
                emphasize: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ── Installments ────────────────────────────────────────────
        Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                _ScheduleTile(row: rows[i]),
                if (i < rows.length - 1) const Divider(height: 1),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          'Overdue installments are highlighted.',
          style: theme.textTheme.labelSmall,
        ),
      ],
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

class _ScheduleTile extends StatelessWidget {
  const _ScheduleTile({required this.row});

  final LoanSchedule row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: row.isOverdue
            ? scheme.errorContainer.withValues(alpha: 0.4)
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 36,
              child: Text(
                '#${row.installmentNo}',
                style: theme.textTheme.titleSmall,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    Formatters.date(row.dueDate),
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    'P ${Formatters.peso(row.principalDue)} \u00b7 '
                    'I ${Formatters.peso(row.interestDue)}',
                    style: theme.textTheme.labelMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  Formatters.peso(row.amountDue),
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  'paid ${Formatters.peso(row.amountPaid)} \u00b7 '
                  'bal ${Formatters.peso(row.balance)}',
                  style: theme.textTheme.labelSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            const SizedBox(width: AppSpacing.sm),
            AppStatusBadge(status: row.status),
          ],
        ),
      ),
    );
  }
}
