import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/features/loans/application/repayment_schedule_rules.dart';
import 'package:lending_app/features/loans/presentation/loan_detail_actions.dart';
import 'package:lending_app/shared/models/loan.dart';

/// LoanDetailPage — §C5 template: header, loan terms + repayment
/// progress, schedule preview and quick links to loan workflows
/// (approval, settlement, restructure, record payment).
class LoanDetailPage extends ConsumerWidget {
  const LoanDetailPage({super.key, required this.loanId});

  final int loanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(loanDetailProvider(loanId));
    return AppPageScaffold(
      title: 'Loan',
      maxWidth: 860,
      onRefresh: () async {
        ref.invalidate(loanDetailProvider(loanId));
        ref.invalidate(loanScheduleProvider(loanId));
        await ref.read(loanDetailProvider(loanId).future);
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
    final user = ref.watch(authControllerProvider).user;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final schedule = ref.watch(loanScheduleProvider(loan.id));
    final repaymentFrequency = RepaymentScheduleRules.frequencyLabel(
      loan.repaymentFrequency,
    );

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
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.payments_outlined,
                  size: 26,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(loan.loanNo, style: theme.textTheme.headlineSmall),
                    Text(loan.borrowerName, style: theme.textTheme.labelMedium),
                  ],
                ),
              ),
              AppStatusBadge(status: loan.status),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ── Written-off banner ──────────────────────────────────────
        if (loan.status == 'written_off') ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: scheme.errorContainer.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.error.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: scheme.error,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      'Written off as bad debt',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Written off on ${Formatters.date(loan.writtenOffAt)}. '
                  'The borrower is blacklisted from new loans. '
                  'Payments can still be recorded as recoveries.',
                  style: theme.textTheme.bodySmall,
                ),
                if ((loan.writeOffReason ?? '').isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Reason: ${loan.writeOffReason}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],

        // ── Loan info ───────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              _row(context, 'Product', loan.productName),
              _row(context, 'Principal', Formatters.peso(loan.principal)),
              _row(
                context,
                'Interest rate',
                Formatters.percent(loan.interestRate / 100),
              ),
              _row(context, 'Loan term', '${loan.termMonths} months'),
              _row(context, 'Repayment frequency', repaymentFrequency),
              if (loan.repaymentFrequency == 'monthly')
                _row(
                  context,
                  'Monthly payment day',
                  'Day ${loan.repaymentDayOfMonth ?? loan.firstPaymentDate?.day ?? '—'}',
                ),
              _row(
                context,
                'First payment',
                Formatters.date(loan.firstPaymentDate),
              ),
              _row(
                context,
                'Total payable',
                Formatters.peso(loan.totalPayable),
                emphasize: true,
              ),
              _row(
                context,
                'Outstanding principal',
                Formatters.peso(loan.outstandingPrincipal),
              ),
              _row(
                context,
                'Outstanding interest',
                Formatters.peso(loan.outstandingInterest),
              ),
              _row(
                context,
                'Outstanding penalty',
                Formatters.peso(loan.outstandingPenalty),
              ),
              _row(
                context,
                'Total outstanding',
                Formatters.peso(loan.outstandingTotal),
                emphasize: true,
              ),
              _progressRow(context),
              _row(
                context,
                'Next due',
                '${Formatters.date(loan.nextDueDate)} \u00b7 ${Formatters.peso(loan.nextDueAmount)}',
              ),
              _row(
                context,
                'Actual release',
                Formatters.date(loan.disbursedAt),
              ),
              if (loan.status == 'pending')
                _row(
                  context,
                  'Planned release',
                  Formatters.date(loan.plannedDisbursementDate),
                ),
              _row(context, 'Maturity', Formatters.date(loan.maturityDate)),
              if ((loan.comakerName ?? '').isNotEmpty)
                _row(context, 'Co-maker', _comakerLabel(loan)),
              if ((loan.collateralType ?? '').isNotEmpty)
                _row(context, 'Collateral', _collateralLabel(loan)),
              if ((loan.collateralDescription ?? '').isNotEmpty)
                _row(context, 'Collateral detail', loan.collateralDescription!),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Schedule preview ────────────────────────────────────────
        AppSectionHeader(
          title: 'Schedule',
          actionLabel: 'View all',
          onAction: () => context.push(Routes.loanSchedule(loan.id)),
        ),
        schedule.when(
          loading: () => const AppLoadingState(height: 120),
          error: (e, _) => const AppEmptyState(
            title: 'Could not load schedule',
            height: 120,
          ),
          data: (rows) {
            final preview = rows.take(5).toList();
            return preview.isEmpty
                ? const AppEmptyState(
                    title: 'No schedule yet',
                    icon: Icons.event_busy_outlined,
                    height: 140,
                  )
                : Container(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < preview.length; i++) ...[
                          AppTransactionTile(
                            title: 'Installment ${preview[i].installmentNo}',
                            subtitle:
                                'Due ${Formatters.date(preview[i].dueDate)}',
                            amount: preview[i].amountDue,
                            status: preview[i].status,
                          ),
                          if (i < preview.length - 1) const Divider(height: 1),
                        ],
                      ],
                    ),
                  );
          },
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Promises to pay ─────────────────────────────────────────
        PromisesSection(loan: loan),
        const SizedBox(height: AppSpacing.xxl),

        // ── Quick links ─────────────────────────────────────────────
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            ActionChip(
              avatar: const Icon(Icons.event_note_outlined, size: 16),
              label: const Text('Schedule'),
              onPressed: () => context.push(Routes.loanSchedule(loan.id)),
            ),
            if (user?.can('payments.record') ?? false)
              ActionChip(
                avatar: const Icon(Icons.payments_outlined, size: 16),
                label: const Text('Record payment'),
                onPressed: () =>
                    context.push('${Routes.recordPayment}?loan=${loan.id}'),
              ),
            if (loan.status == 'pending' && (user?.can('loans.approve') ?? false))
              ActionChip(
                avatar: const Icon(Icons.check_circle_outline, size: 16),
                label: const Text('Approval'),
                onPressed: () => context.push(Routes.loanApproval(loan.id)),
              ),
            if (user?.can('loans.settle') ?? false)
              ActionChip(
                avatar: const Icon(Icons.handshake_outlined, size: 16),
                label: const Text('Settlement'),
                onPressed: () => context.push(Routes.loanSettlement(loan.id)),
              ),
            if (user?.can('loans.restructure') ?? false)
              ActionChip(
                avatar: const Icon(Icons.autorenew, size: 16),
                label: const Text('Restructure'),
                onPressed: () => context.push(Routes.loanRestructure(loan.id)),
              ),
            if (loan.status == 'active' || loan.status == 'overdue') ...[
              if (user?.can('collections.manage') ?? false)
                ActionChip(
                  avatar: const Icon(Icons.handshake_outlined, size: 16),
                  label: const Text('Log promise'),
                  onPressed: () => logPromise(context, ref, loan),
                ),
              if (user?.can('loans.writeoff') ?? false)
                ActionChip(
                  avatar: Icon(
                    Icons.gpp_bad_outlined,
                    size: 16,
                    color: scheme.error,
                  ),
                  label:
                      Text('Write off', style: TextStyle(color: scheme.error)),
                  onPressed: () => confirmWriteOff(context, ref, loan),
                ),
            ],
            ActionChip(
              avatar: const Icon(Icons.person_outline, size: 16),
              label: const Text('Borrower'),
              onPressed: () =>
                  context.push(Routes.borrowerDetail(loan.borrowerId)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _progressRow(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Repaid', style: theme.textTheme.labelMedium),
              Text(
                '${Formatters.percent(loan.progress)} of ${Formatters.peso(loan.totalPayable)}',
                style: theme.textTheme.labelMedium,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: loan.progress,
              minHeight: 8,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }

  String _comakerLabel(Loan loan) {
    final parts = <String>[loan.comakerName ?? ''];
    if ((loan.comakerRelation ?? '').isNotEmpty) {
      parts.add('(${loan.comakerRelation})');
    }
    if ((loan.comakerPhone ?? '').isNotEmpty) {
      parts.add('· ${loan.comakerPhone}');
    }
    return parts.join(' ');
  }

  String _collateralLabel(Loan loan) {
    final base = loan.collateralType ?? '';
    return loan.collateralValue != null
        ? '$base · ${Formatters.peso(loan.collateralValue!)}'
        : base;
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
