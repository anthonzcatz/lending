import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/shared/models/loan.dart';

/// LoanProductListPage — catalog of loan products with rate, term,
/// amount range and availability. Pull-to-refresh + pagination.
class LoanProductListPage extends ConsumerWidget {
  const LoanProductListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(loanProductsProvider);
    final scheme = Theme.of(context).colorScheme;
    final user = ref.watch(authControllerProvider).user;
    final canManageProducts =
        user != null && user.hasCentralAccess && user.can('settings.manage');

    return AppPageScaffold(
      title: 'Loan products',
      actions: [
        if (canManageProducts)
          IconButton(
            tooltip: 'New loan product',
            onPressed: () => context.push(Routes.loanProductCreate),
            icon: const Icon(Icons.add),
          ),
      ],
      maxWidth: 900,
      onRefresh: () async {
        ref.invalidate(loanProductsProvider);
        await ref.read(loanProductsProvider.future);
      },
      child: products.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () => ref.invalidate(loanProductsProvider),
        ),
        data: (page) => page.items.isEmpty
            ? const AppEmptyState(
                title: 'No loan products',
                message: 'Loan products will appear here.',
                icon: Icons.inventory_2_outlined,
                height: 300,
              )
            : Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < page.items.length; i++) ...[
                          _ProductTile(product: page.items[i]),
                          if (i < page.items.length - 1)
                            const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
                  AppPagination(
                    page: page.page,
                    lastPage: page.lastPage,
                    total: page.total,
                    perPage: page.perPage,
                    onPageChanged: (p) =>
                        ref.read(loanProductPageProvider.notifier).state = p,
                  ),
                ],
              ),
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({required this.product});

  final LoanProduct product;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: () => context.push(Routes.loanProductDetail(product.id)),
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
                    product.name,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${Formatters.percent(product.interestRate / 100)} \u00b7 '
                    '${Formatters.titleCase(product.interestType)} \u00b7 '
                    '${product.termMonths} months',
                    style: theme.textTheme.labelMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    product.maxAmount > 0
                        ? '${Formatters.peso(product.minAmount, showCents: false)} '
                              '\u2013 ${Formatters.peso(product.maxAmount, showCents: false)}'
                        : 'From ${Formatters.peso(product.minAmount, showCents: false)}',
                    style: theme.textTheme.labelSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            AppStatusBadge(
              status: product.isActive ? 'active' : 'closed',
              label: product.isActive ? 'Active' : 'Inactive',
            ),
            Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
