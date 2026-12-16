import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_badges.dart';
import '../../../core/widgets/app_cards.dart';
import '../../../core/widgets/app_page_scaffold.dart';
import '../../../core/widgets/app_states.dart';
import '../../../shared/models/borrower.dart';
import '../data/borrower_repository.dart';
import '../../../shared/models/loan.dart';
import '../application/borrower_providers.dart';

/// BorrowerDetailPage — §C5 template: header, status, profile,
/// outstanding summary, active loans, recent payments, documents,
/// activity.
class BorrowerDetailPage extends ConsumerWidget {
  const BorrowerDetailPage({super.key, required this.borrowerId});

  final int borrowerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(borrowerDetailProvider(borrowerId));
    return AppPageScaffold(
      title: 'Borrower',
      maxWidth: 860,
      onRefresh: () async =>
          ref.invalidate(borrowerDetailProvider(borrowerId)),
      actions: [
        TextButton.icon(
          onPressed: () => context.push(Routes.borrowerEdit(borrowerId)),
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: const Text('Edit'),
        ),
      ],
      child: detail.when(
        loading: () => const AppLoadingState(height: 400),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 400,
          onRetry: () => ref.invalidate(borrowerDetailProvider(borrowerId)),
        ),
        data: (b) => _Body(borrower: b),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.borrower});

  final Borrower borrower;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final loans = ref.watch(borrowerLoansProvider(borrower.id));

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
              CircleAvatar(
                radius: 28,
                backgroundColor: scheme.primaryContainer,
                child: Text(
                  borrower.initials,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(borrower.fullName,
                        style: theme.textTheme.headlineSmall),
                    Text(
                      borrower.referenceNo,
                      style: theme.textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AppStatusBadge(status: borrower.status),
                  if (borrower.riskLevel != 'normal') ...[
                    const SizedBox(height: AppSpacing.xs),
                    AppStatusBadge(status: borrower.riskLevel),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ── Contact + summary ───────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              _row(context, 'Phone', borrower.phone ?? '\u2014'),
              _row(context, 'Email', borrower.email ?? '\u2014'),
              _row(context, 'Address', borrower.address ?? '\u2014'),
              _row(context, 'Active loans', '${borrower.activeLoans}'),
              _row(
                context,
                'Total outstanding',
                Formatters.peso(borrower.totalOutstanding),
                emphasize: true,
              ),
              _row(context, 'Client since', Formatters.date(borrower.createdAt)),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    SizedBox(
                      width: 140,
                      child: Text('Risk level',
                          style: theme.textTheme.labelMedium),
                    ),
                    Expanded(
                      child: Text(
                        borrower.riskLevel == 'blacklisted'
                            ? 'Blacklisted — no new loans'
                            : borrower.riskLevel == 'watch'
                                ? 'Watchlist'
                                : 'Normal',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          _changeRiskLevel(context, ref, borrower),
                      child: const Text('Change'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Loans ───────────────────────────────────────────────────
        AppSectionHeader(
          title: 'Loans',
          actionLabel: 'View all',
          onAction: () =>
              context.push(Routes.borrowerLoans(borrower.id)),
        ),
        loans.when(
          loading: () => const AppLoadingState(height: 120),
          error: (e, _) => const AppEmptyState(
            title: 'Could not load loans',
            height: 120,
          ),
          data: (page) => page.items.isEmpty
              ? const AppEmptyState(
                  title: 'No loans yet',
                  icon: Icons.payments_outlined,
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
                      for (final loan in page.items.take(4))
                        _LoanRow(loan: loan),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Quick links ─────────────────────────────────────────────
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            ActionChip(
              avatar: const Icon(Icons.receipt_long_outlined, size: 16),
              label: const Text('Payment history'),
              onPressed: () =>
                  context.push(Routes.borrowerPayments(borrower.id)),
            ),
            ActionChip(
              avatar: const Icon(Icons.folder_outlined, size: 16),
              label: const Text('Documents'),
              onPressed: () =>
                  context.push(Routes.borrowerDocuments(borrower.id)),
            ),
            ActionChip(
              avatar: const Icon(Icons.add_card_outlined, size: 16),
              label: const Text('New loan application'),
              onPressed: () => context.push(
                '${Routes.loanApply}?borrower=${borrower.id}',
              ),
            ),
          ],
        ),
        if (borrower.notes != null && borrower.notes!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xxl),
          const AppSectionHeader(title: 'Notes'),
          Text(borrower.notes!, style: theme.textTheme.bodyMedium),
        ],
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

class _LoanRow extends StatelessWidget {
  const _LoanRow({required this.loan});

  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => context.push(Routes.loanDetail(loan.id)),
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
                  Text(loan.loanNo, style: theme.textTheme.titleSmall),
                  Text(
                    '${loan.productName} \u00b7 next due ${Formatters.date(loan.nextDueDate)}',
                    style: theme.textTheme.labelMedium,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  Formatters.peso(loan.outstandingTotal),
                  style: theme.textTheme.titleSmall,
                ),
                Text('of ${Formatters.peso(loan.totalPayable)}',
                    style: theme.textTheme.labelSmall),
              ],
            ),
            const SizedBox(width: AppSpacing.sm),
            AppStatusBadge(status: loan.status),
          ],
        ),
      ),
    );
  }
}

Future<void> _changeRiskLevel(
    BuildContext context, WidgetRef ref, Borrower borrower) async {
  String selected = borrower.riskLevel;
  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        title: const Text('Risk level'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (value, label, hint) in [
              ('normal', 'Normal', 'Good standing'),
              ('watch', 'Watchlist', 'Monitor closely — loans still allowed'),
              ('blacklisted', 'Blacklisted', 'New loan applications are blocked'),
            ])
              ListTile(
                leading: Icon(
                  selected == value
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected == value
                      ? Theme.of(dialogContext).colorScheme.primary
                      : null,
                ),
                title: Text(label),
                subtitle: Text(hint),
                onTap: () => setState(() => selected = value),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (saved != true) return;
  try {
    await ref.read(borrowerRepositoryProvider).update(
      borrower.id,
      {'risk_level': selected},
    );
    ref.invalidate(borrowerDetailProvider(borrower.id));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Risk level updated')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }
}
