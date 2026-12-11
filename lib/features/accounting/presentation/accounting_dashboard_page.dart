import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/accounting/application/accounting_providers.dart';

/// AccountingDashboardPage — cash-position KPIs plus quick links into
/// the chart of accounts, journal, ledger, expenses, cash, banks and
/// reconciliation screens.
class AccountingDashboardPage extends ConsumerWidget {
  const AccountingDashboardPage({super.key});

  static double _value(Map<String, dynamic> payload, String key) =>
      (payload[key] as num?)?.toDouble() ?? 0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final position = ref.watch(cashPositionProvider);
    final width = MediaQuery.sizeOf(context).width;
    final layout = layoutClassFor(width);
    final kpiColumns = switch (layout) {
      LayoutClass.compact => 2,
      LayoutClass.medium => 3,
      LayoutClass.expanded => 4,
    };

    return AppPageScaffold(
      title: 'Accounting',
      maxWidth: AppDimensions.wideContentMaxWidth,
      onRefresh: () async {
        ref.invalidate(cashPositionProvider);
        await ref.read(cashPositionProvider.future);
      },
      child: position.when(
        loading: () => const AppLoadingState(height: 400),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 400,
          onRetry: () => ref.invalidate(cashPositionProvider),
        ),
        data: (payload) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GridView.count(
              crossAxisCount: kpiColumns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: AppSpacing.md,
              crossAxisSpacing: AppSpacing.md,
              childAspectRatio:
                  layout == LayoutClass.compact ? 1.5 : 1.7,
              children: [
                AppSummaryCard(
                  label: 'Cash on hand',
                  value: _value(payload, 'cash_on_hand'),
                  icon: Icons.payments_outlined,
                  compact: layout == LayoutClass.compact,
                ),
                AppSummaryCard(
                  label: 'Bank total',
                  value: _value(payload, 'bank_total'),
                  icon: Icons.account_balance_outlined,
                  compact: layout == LayoutClass.compact,
                ),
                AppSummaryCard(
                  label: 'Receivable',
                  value: _value(payload, 'receivable'),
                  icon: Icons.trending_up,
                  compact: layout == LayoutClass.compact,
                ),
                AppSummaryCard(
                  label: 'Payables',
                  value: _value(payload, 'payables'),
                  icon: Icons.trending_down,
                  compact: layout == LayoutClass.compact,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxl),
            const AppSectionHeader(title: 'Manage'),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.account_tree_outlined,
                      size: 16),
                  label: const Text('Chart of accounts'),
                  onPressed: () =>
                      context.push(Routes.chartOfAccounts),
                ),
                ActionChip(
                  avatar:
                      const Icon(Icons.book_outlined, size: 16),
                  label: const Text('Journal entries'),
                  onPressed: () => context.push(Routes.journalEntry),
                ),
                ActionChip(
                  avatar: const Icon(Icons.menu_book_outlined,
                      size: 16),
                  label: const Text('General ledger'),
                  onPressed: () =>
                      context.push(Routes.generalLedger),
                ),
                ActionChip(
                  avatar: const Icon(Icons.receipt_long_outlined,
                      size: 16),
                  label: const Text('Expenses'),
                  onPressed: () => context.push(Routes.expenses),
                ),
                ActionChip(
                  avatar: const Icon(Icons.payments_outlined,
                      size: 16),
                  label: const Text('Cash management'),
                  onPressed: () =>
                      context.push(Routes.cashManagement),
                ),
                ActionChip(
                  avatar: const Icon(Icons.account_balance,
                      size: 16),
                  label: const Text('Bank accounts'),
                  onPressed: () =>
                      context.push(Routes.bankAccounts),
                ),
                ActionChip(
                  avatar: const Icon(Icons.fact_check_outlined,
                      size: 16),
                  label: const Text('Reconciliation'),
                  onPressed: () =>
                      context.push(Routes.bankReconciliation),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
