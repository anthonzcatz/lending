import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/shared/models/loan.dart';
import 'package:lending_app/shared/models/payment.dart';

/// CollectionDetailPage — a loan's collection position: header,
/// outstanding breakdown (principal / interest / penalty), the
/// upcoming amortization schedule and a "Record payment" action.
class CollectionDetailPage extends ConsumerWidget {
  const CollectionDetailPage({super.key, required this.loanId});

  final int loanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(loanDetailProvider(loanId));
    return AppPageScaffold(
      title: 'Collection account',
      maxWidth: 860,
      onRefresh: () async {
        ref.invalidate(loanDetailProvider(loanId));
        ref.invalidate(loanScheduleProvider(loanId));
      },
      child: detail.when(
        loading: () => const AppLoadingState(height: 400),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 400,
          onRetry: () => ref.invalidate(loanDetailProvider(loanId)),
        ),
        data: (loan) => _Body(loan: loan),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.loan});

  final Loan loan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final schedule = ref.watch(loanScheduleProvider(loan.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Header card ─────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(loan.loanNo, style: theme.textTheme.headlineSmall),
                    Text(
                      [
                        loan.borrowerName,
                        if (loan.productName.isNotEmpty) loan.productName,
                      ].join('  \u00b7  '),
                      style: theme.textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
              AppStatusBadge(status: loan.status),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ── Outstanding breakdown ───────────────────────────────────
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              _row(
                context,
                'Principal outstanding',
                Formatters.peso(loan.outstandingPrincipal),
              ),
              _row(
                context,
                'Interest outstanding',
                Formatters.peso(loan.outstandingInterest),
              ),
              _row(
                context,
                'Penalty outstanding',
                Formatters.peso(loan.outstandingPenalty),
              ),
              const Divider(height: AppSpacing.xl),
              _row(
                context,
                'Total outstanding',
                Formatters.peso(loan.outstandingTotal),
                emphasize: true,
              ),
              _row(
                context,
                'Next due',
                '${Formatters.date(loan.nextDueDate)}  \u00b7  '
                    '${Formatters.peso(loan.nextDueAmount)}',
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ── Record payment ──────────────────────────────────────────
        AppPrimaryButton(
          label: 'Record payment',
          icon: Icons.add_card_outlined,
          expand: true,
          onPressed: () =>
              context.push('${Routes.recordPayment}?loan=${loan.id}'),
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Upcoming schedule ───────────────────────────────────────
        const AppSectionHeader(title: 'Upcoming schedule'),
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Text(
            'Tap an installment to preselect it, then add more installments on the payment screen.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        schedule.when(
          loading: () => const AppLoadingState(height: 120),
          error: (e, _) => const AppEmptyState(
            title: 'Could not load schedule',
            height: 120,
          ),
          data: (rows) {
            final upcoming = rows.where((s) => s.balance > 0).toList()
              ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
            if (upcoming.isEmpty) {
              return const AppEmptyState(
                title: 'Nothing left to collect',
                message: 'Every scheduled installment has been settled.',
                icon: Icons.task_alt_outlined,
                height: 140,
              );
            }
            final visible = upcoming.take(6).toList();
            return Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < visible.length; i++) ...[
                    _ScheduleRow(schedule: visible[i]),
                    if (i < visible.length - 1) const Divider(height: 1),
                  ],
                ],
              ),
            );
          },
        ),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool emphasize = false,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 160,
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

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({required this.schedule});

  final LoanSchedule schedule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = schedule.isOverdue ? 'overdue' : schedule.status;
    return InkWell(
      onTap: () => context.push(
        Routes.recordPaymentForLoan(schedule.loanId),
        extra: [
          SchedulePaymentAllocation(
            scheduleId: schedule.id,
            amount: schedule.balance,
          ),
        ],
      ),
      child: Padding(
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
                    'Installment ${schedule.installmentNo}',
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    'Due ${Formatters.date(schedule.dueDate)}',
                    style: theme.textTheme.labelMedium,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  Formatters.peso(schedule.balance),
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  'of ${Formatters.peso(schedule.amountDue)}',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
            const SizedBox(width: AppSpacing.sm),
            AppStatusBadge(status: status),
            const SizedBox(width: AppSpacing.xs),
            Icon(Icons.add_card_outlined, size: 18, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}
