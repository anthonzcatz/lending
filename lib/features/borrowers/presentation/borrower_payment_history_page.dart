import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/borrowers/application/borrower_providers.dart';

/// BorrowerPaymentHistoryPage — payments made by one borrower,
/// tapping a row opens the receipt.
class BorrowerPaymentHistoryPage extends ConsumerWidget {
  const BorrowerPaymentHistoryPage({super.key, required this.borrowerId});

  final int borrowerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final payments = ref.watch(borrowerPaymentsProvider(borrowerId));
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Payment history',
      maxWidth: AppDimensions.contentMaxWidth,
      onRefresh: () async {
        ref.invalidate(borrowerPaymentsProvider(borrowerId));
        await ref.read(borrowerPaymentsProvider(borrowerId).future);
      },
      child: payments.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () =>
              ref.invalidate(borrowerPaymentsProvider(borrowerId)),
        ),
        data: (page) => page.items.isEmpty
            ? const AppEmptyState(
                title: 'No payments yet',
                icon: Icons.receipt_long_outlined,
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
                    for (var i = 0; i < page.items.length; i++) ...[
                      AppTransactionTile(
                        title: page.items[i].receiptNo,
                        subtitle:
                            '${Formatters.date(page.items[i].paidAt)}  ·  ${Formatters.titleCase(page.items[i].method)}',
                        amount: page.items[i].amount,
                        status: page.items[i].status,
                        onTap: () => context.push(
                          Routes.paymentReceipt(page.items[i].id),
                        ),
                      ),
                      if (i < page.items.length - 1)
                        const Divider(height: 1),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}
