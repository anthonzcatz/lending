import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/accounting/application/accounting_providers.dart';
import 'package:lending_app/features/accounting/presentation/bank_account_form_dialog.dart';
import 'package:lending_app/shared/models/accounting.dart';

/// BankAccountsPage — configured bank accounts with masked numbers,
/// balances and last-reconciled dates. Tapping one opens the
/// reconciliation screen filtered to it.
class BankAccountsPage extends ConsumerWidget {
  const BankAccountsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(bankAccountsProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Bank accounts',
      maxWidth: 860,
      floatingAction: FloatingActionButton.extended(
        onPressed: () async {
          final created = await showDialog<bool>(
            context: context,
            builder: (_) => const BankAccountFormDialog(),
          );
          if (created == true) ref.invalidate(bankAccountsProvider);
        },
        icon: const Icon(Icons.add_outlined, size: 20),
        label: const Text('New account'),
      ),
      onRefresh: () async {
        ref.invalidate(bankAccountsProvider);
        await ref.read(bankAccountsProvider.future);
      },
      child: accounts.when(
        loading: () => const AppLoadingState(height: 400),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 400,
          onRetry: () => ref.invalidate(bankAccountsProvider),
        ),
        data: (list) => list.isEmpty
            ? const AppEmptyState(
                title: 'No bank accounts',
                message:
                    'Add your first bank account with the button below.',
                icon: Icons.account_balance_outlined,
                height: 300,
              )
            : Container(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < list.length; i++) ...[
                      _BankAccountTile(
                        account: list[i],
                        onEdit: () async {
                          final changed = await showDialog<bool>(
                            context: context,
                            builder: (_) =>
                                BankAccountFormDialog(account: list[i]),
                          );
                          if (changed == true) {
                            ref.invalidate(bankAccountsProvider);
                          }
                        },
                      ),
                      if (i < list.length - 1) const Divider(height: 1),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

class _BankAccountTile extends StatelessWidget {
  const _BankAccountTile({required this.account, this.onEdit});

  final BankAccount account;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: () => context.push(
        '${Routes.bankReconciliation}?account=${account.id}',
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: scheme.primaryContainer,
              child: Icon(
                Icons.account_balance,
                size: 18,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account.bankName,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${account.accountName} · ${account.maskedAccountNo}',
                    style: theme.textTheme.labelMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    'Last reconciled ${Formatters.date(account.lastReconciledAt)}',
                    style: theme.textTheme.labelMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  Formatters.peso(account.balance),
                  style: theme.textTheme.titleSmall,
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onEdit != null)
                      InkWell(
                        onTap: onEdit,
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(Icons.edit_outlined,
                              size: 16, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    Icon(Icons.chevron_right,
                        size: 18, color: scheme.onSurfaceVariant),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
