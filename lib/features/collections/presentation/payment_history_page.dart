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
import 'package:lending_app/features/collections/application/collection_providers.dart';
import 'package:lending_app/shared/models/payment.dart';

/// PaymentHistoryPage — paginated, searchable, filterable ledger of
/// posted and reversed payments. Tap a row for the receipt.
class PaymentHistoryPage extends ConsumerWidget {
  const PaymentHistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(paymentQueryProvider);
    final list = ref.watch(paymentHistoryProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Payment history',
      maxWidth: 900,
      onRefresh: () async {
        ref.invalidate(paymentHistoryProvider);
        await ref.read(paymentHistoryProvider.future);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSearchField(
            hint: 'Search receipt, borrower, or loan no.',
            onChanged: (v) => ref.read(paymentQueryProvider.notifier).state =
                query.copyWith(search: v, page: 1),
          ),
          const SizedBox(height: AppSpacing.md),
          AppFilterPanel(
            filters: const [
              AppFilterOption(
                key: 'method',
                label: 'Method',
                options: ['cash', 'gcash', 'bank_transfer', 'qrph', 'check'],
              ),
              AppFilterOption(
                key: 'status',
                label: 'Status',
                options: ['posted', 'reversed'],
              ),
            ],
            values: query.filters,
            onChanged: (v) => ref.read(paymentQueryProvider.notifier).state =
                query.copyWith(filters: v, page: 1),
            onClear: () => ref.read(paymentQueryProvider.notifier).state =
                const ListQuery(),
          ),
          list.when(
            loading: () => const AppSkeletonList(),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 300,
              onRetry: () => ref.invalidate(paymentHistoryProvider),
            ),
            data: (page) => page.items.isEmpty
                ? AppEmptyState(
                    title: 'No payments found',
                    message: query.search.isEmpty
                        ? 'Recorded payments will appear here.'
                        : 'No payments match "${query.search}".',
                    icon: Icons.receipt_long_outlined,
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
                              _PaymentTile(payment: page.items[i]),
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
                            ref.read(paymentQueryProvider.notifier).state =
                                query.copyWith(page: p),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: () => context.push(Routes.paymentReceipt(payment.id)),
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
                    payment.receiptNo.isEmpty
                        ? 'Receipt #${payment.id}'
                        : payment.receiptNo,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (payment.borrowerName.isNotEmpty ||
                      payment.loanNo.isNotEmpty)
                    Text(
                      [
                        if (payment.borrowerName.isNotEmpty)
                          payment.borrowerName,
                        if (payment.loanNo.isNotEmpty) payment.loanNo,
                      ].join('  \u00b7  '),
                      style: theme.textTheme.labelMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  Text(
                    Formatters.date(payment.paidAt),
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
                  Formatters.peso(payment.amount),
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  Formatters.titleCase(payment.method),
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
            const SizedBox(width: AppSpacing.sm),
            AppStatusBadge(status: payment.status),
            Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
