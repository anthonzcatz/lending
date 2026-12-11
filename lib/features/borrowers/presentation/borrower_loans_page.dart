import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/utils/paginated.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/borrowers/application/borrower_providers.dart';
import 'package:lending_app/features/borrowers/data/borrower_repository.dart';
import 'package:lending_app/shared/models/loan.dart';

final _loansPageProvider = StateProvider.autoDispose<int>((ref) => 1);

/// Pages beyond the first reuse the repository's page parameter —
/// [borrowerLoansProvider] already covers page one.
final _borrowerLoansExtraProvider = FutureProvider.autoDispose
    .family<Paginated<Loan>, ({int id, int page})>((ref, arg) {
  return ref
      .watch(borrowerRepositoryProvider)
      .loans(arg.id, page: arg.page);
});

/// BorrowerLoansPage — every loan for one borrower, paginated.
class BorrowerLoansPage extends ConsumerWidget {
  const BorrowerLoansPage({super.key, required this.borrowerId});

  final int borrowerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(_loansPageProvider);
    final provider = page == 1
        ? borrowerLoansProvider(borrowerId)
        : _borrowerLoansExtraProvider((id: borrowerId, page: page));
    final loans = ref.watch(provider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Loans',
      onRefresh: () async {
        ref.invalidate(provider);
        await ref.read(provider.future);
      },
      child: loans.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () => ref.invalidate(provider),
        ),
        data: (paged) => paged.items.isEmpty
            ? const AppEmptyState(
                title: 'No loans yet',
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
                        for (var i = 0; i < paged.items.length; i++) ...[
                          _LoanTile(loan: paged.items[i]),
                          if (i < paged.items.length - 1)
                            const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
                  AppPagination(
                    page: paged.page,
                    lastPage: paged.lastPage,
                    total: paged.total,
                    perPage: paged.perPage,
                    onPageChanged: (p) =>
                        ref.read(_loansPageProvider.notifier).state = p,
                  ),
                ],
              ),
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
                    '${loan.productName} · ${loan.termMonths} months',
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
                  Formatters.peso(loan.outstandingTotal),
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  'outstanding',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
            const SizedBox(width: AppSpacing.sm),
            AppStatusBadge(status: loan.status),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
