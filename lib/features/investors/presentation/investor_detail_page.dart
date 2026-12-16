import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/investors/application/investor_providers.dart';
import 'package:lending_app/features/investors/presentation/investor_form_dialog.dart';
import 'package:lending_app/shared/models/investor.dart';

/// InvestorDetailPage — header, contact + capital summary, capital
/// transaction history, and quick links for contribution, withdrawal
/// and statement routes.
class InvestorDetailPage extends ConsumerWidget {
  const InvestorDetailPage({super.key, required this.investorId});

  final int investorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(investorDetailProvider(investorId));
    final investor = detail.valueOrNull;
    return AppPageScaffold(
      title: 'Investor',
      maxWidth: 860,
      actions: [
        if (investor != null)
          IconButton(
            tooltip: 'Edit investor',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              final changed = await showDialog<bool>(
                context: context,
                builder: (_) => InvestorFormDialog(investor: investor),
              );
              if (changed == true) {
                ref.invalidate(investorDetailProvider(investorId));
                ref.invalidate(investorListProvider);
              }
            },
          ),
      ],
      onRefresh: () async {
        ref.invalidate(investorDetailProvider(investorId));
        ref.invalidate(capitalHistoryProvider(investorId));
      },
      child: detail.when(
        loading: () => const AppLoadingState(height: 400),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 400,
          onRetry: () =>
              ref.invalidate(investorDetailProvider(investorId)),
        ),
        data: (investor) => _Body(investor: investor),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.investor});

  final Investor investor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final history = ref.watch(capitalHistoryProvider(investor.id));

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
                  investor.name.isEmpty
                      ? '?'
                      : investor.name[0].toUpperCase(),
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
                    Text(investor.name,
                        style: theme.textTheme.headlineSmall),
                    Text(
                      'Investor since ${Formatters.date(investor.joinedAt)}',
                      style: theme.textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
              AppStatusBadge(status: investor.status),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ── Contact + capital summary ───────────────────────────────
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              _row(context, 'Email', investor.email ?? '—'),
              _row(context, 'Phone', investor.phone ?? '—'),
              _row(
                context,
                'Share',
                '${investor.sharePercent.toStringAsFixed(1)}%',
              ),
              _row(
                context,
                'Total capital',
                Formatters.peso(investor.totalCapital),
                emphasize: true,
              ),
              _row(
                context,
                'Profit earned',
                Formatters.peso(investor.profitEarned),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Quick links ─────────────────────────────────────────────
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            ActionChip(
              avatar: const Icon(Icons.add_circle_outline, size: 16),
              label: const Text('Contribution'),
              onPressed: () =>
                  context.push(Routes.investorContribution(investor.id)),
            ),
            ActionChip(
              avatar: const Icon(Icons.remove_circle_outline, size: 16),
              label: const Text('Withdrawal'),
              onPressed: () =>
                  context.push(Routes.investorWithdrawal(investor.id)),
            ),
            ActionChip(
              avatar: const Icon(Icons.description_outlined, size: 16),
              label: const Text('Statement'),
              onPressed: () =>
                  context.push(Routes.investorStatement(investor.id)),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Capital history ─────────────────────────────────────────
        const AppSectionHeader(title: 'Capital history'),
        history.when(
          loading: () => const AppLoadingState(height: 160),
          error: (e, _) => AppErrorState(
            message: e.toString(),
            height: 160,
            onRetry: () =>
                ref.invalidate(capitalHistoryProvider(investor.id)),
          ),
          data: (page) => page.items.isEmpty
              ? const AppEmptyState(
                  title: 'No capital transactions yet',
                  icon: Icons.account_balance_outlined,
                  height: 140,
                )
              : Column(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border:
                            Border.all(color: scheme.outlineVariant),
                      ),
                      child: Column(
                        children: [
                          for (final tx in page.items)
                            _CapitalTransactionRow(tx: tx),
                        ],
                      ),
                    ),
                    AppPagination(
                      page: page.page,
                      lastPage: page.lastPage,
                      total: page.total,
                      perPage: page.perPage,
                      onPageChanged: (p) => ref
                          .read(capitalHistoryPageProvider.notifier)
                          .state = p,
                    ),
                  ],
                ),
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

class _CapitalTransactionRow extends StatelessWidget {
  const _CapitalTransactionRow({required this.tx});

  final CapitalTransaction tx;

  @override
  Widget build(BuildContext context) {
    return AppTransactionTile(
      title: Formatters.date(tx.transactedAt),
      subtitle: tx.notes == null || tx.notes!.isEmpty ? null : tx.notes,
      amount: tx.amount,
      trailing: AppStatusBadge(
        status: tx.isContribution ? 'paid' : 'pending',
        label: Formatters.titleCase(tx.type),
      ),
    );
  }
}
