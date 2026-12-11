import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/accounting/application/accounting_providers.dart';
import 'package:lending_app/shared/models/accounting.dart';

/// ChartOfAccountsPage — accounts grouped by type (asset, liability,
/// equity, income, expense) with running balances. Tapping an account
/// opens the general ledger filtered to it.
class ChartOfAccountsPage extends ConsumerWidget {
  const ChartOfAccountsPage({super.key});

  static const _typeOrder = [
    'asset',
    'liability',
    'equity',
    'income',
    'expense',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(chartOfAccountsProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Chart of accounts',
      maxWidth: 860,
      onRefresh: () async {
        ref.invalidate(chartOfAccountsProvider);
        await ref.read(chartOfAccountsProvider.future);
      },
      child: accounts.when(
        loading: () => const AppLoadingState(height: 400),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 400,
          onRetry: () => ref.invalidate(chartOfAccountsProvider),
        ),
        data: (list) {
          if (list.isEmpty) {
            return const AppEmptyState(
              title: 'No accounts yet',
              message:
                  'The chart of accounts is seeded by the API.',
              icon: Icons.account_tree_outlined,
              height: 300,
            );
          }
          final grouped = <String, List<Account>>{};
          for (final account in list) {
            grouped.putIfAbsent(account.type, () => []).add(account);
          }
          final types = [
            ..._typeOrder.where(grouped.containsKey),
            ...grouped.keys.where((t) => !_typeOrder.contains(t)),
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final type in types) ...[
                AppSectionHeader(title: Formatters.titleCase(type)),
                Container(
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      for (final account in grouped[type]!)
                        AppTransactionTile(
                          title: account.name,
                          subtitle: account.code,
                          amount: account.balance,
                          onTap: () => context.push(
                            '${Routes.generalLedger}?account=${account.id}',
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),
              ],
            ],
          );
        },
      ),
    );
  }
}
