import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/utils/list_query.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_filter_panel.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import '../../../core/widgets/app_skeleton.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/shared/models/loan.dart';

/// LoanListPage — search (debounced), status + product filters,
/// pagination, pull-to-refresh, empty/error/retry states.
class LoanListPage extends ConsumerWidget {
  const LoanListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(loanQueryProvider);
    final list = ref.watch(loanListProvider);
    final productItems =
        ref.watch(loanProductsProvider).value?.items ?? const <LoanProduct>[];
    final scheme = Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 520;
    final canCreateLoans =
        ref.watch(authControllerProvider).user?.can('loans.create') ?? false;

    return AppPageScaffold(
      title: 'Loans',
      showBack: false,
      maxWidth: 900,
      onRefresh: () async {
        ref.invalidate(loanListProvider);
        await ref.read(loanListProvider.future);
      },
      floatingAction: canCreateLoans
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Routes.loanApply),
              icon: const Icon(Icons.add_card_outlined, size: 20),
              label: const Text('Apply'),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: AppSearchField(
                  hint: 'Search borrower/loan',
                  onChanged: (v) => ref.read(loanQueryProvider.notifier).state =
                      query.copyWith(search: v, page: 1),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (compact)
                IconButton.filledTonal(
                  tooltip: 'Loan products',
                  icon: const Icon(Icons.inventory_2_outlined, size: 20),
                  onPressed: () => context.push(Routes.loanProducts),
                )
              else
                ActionChip(
                  avatar: const Icon(Icons.inventory_2_outlined, size: 16),
                  label: const Text('Products'),
                  onPressed: () => context.push(Routes.loanProducts),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          AppFilterPanel(
            filters: [
              const AppFilterOption(
                key: 'status',
                label: 'Status',
                options: [
                  'pending',
                  'approved',
                  'active',
                  'settled',
                  'overdue',
                  'written_off',
                  'rejected',
                ],
              ),
              if (productItems.isNotEmpty)
                AppFilterOption(
                  key: 'product',
                  label: 'Product',
                  options: [for (final p in productItems) p.name],
                ),
            ],
            values: query.filters,
            onChanged: (v) => ref.read(loanQueryProvider.notifier).state = query
                .copyWith(filters: v, page: 1),
            onClear: () =>
                ref.read(loanQueryProvider.notifier).state = const ListQuery(),
          ),
          list.when(
            loading: () => const AppSkeletonList(),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 300,
              onRetry: () => ref.invalidate(loanListProvider),
            ),
            data: (page) => page.items.isEmpty
                ? AppEmptyState(
                    title: 'No loans found',
                    message: query.search.isEmpty
                        ? 'Loan applications will appear here.'
                        : 'No loans match "${query.search}".',
                    icon: Icons.payments_outlined,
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
                              _LoanTile(loan: page.items[i]),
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
                            ref.read(loanQueryProvider.notifier).state = query
                                .copyWith(page: p),
                      ),
                    ],
                  ),
          ),
          if (compact)
            const SizedBox(height: AppSpacing.massive + AppSpacing.xxxl),
        ],
      ),
    );
  }
}

class _LoanTile extends StatelessWidget {
  const _LoanTile({required this.loan});

  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
                  Text(
                    loan.loanNo,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    loan.borrowerName,
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    loan.productName,
                    style: theme.textTheme.labelMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    'Next due ${Formatters.date(loan.nextDueDate)}',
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
                  Formatters.peso(loan.outstandingTotal),
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                AppStatusBadge(status: loan.status),
              ],
            ),
            Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
