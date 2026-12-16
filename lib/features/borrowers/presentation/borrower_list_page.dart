import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/list_query.dart';
import '../../../core/widgets/app_fields.dart';
import '../../../core/widgets/app_filter_panel.dart';
import '../../../core/widgets/app_page_scaffold.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_states.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../application/borrower_providers.dart';

/// BorrowerListPage — search (debounced), status filter, sorting,
/// pagination, pull-to-refresh, empty/error/retry states.
class BorrowerListPage extends ConsumerWidget {
  const BorrowerListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(borrowerQueryProvider);
    final list = ref.watch(borrowerListProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Borrowers',
      showBack: false,
      maxWidth: 900,
      onRefresh: () async {
        ref.invalidate(borrowerListProvider);
        await ref.read(borrowerListProvider.future);
      },
      floatingAction: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.borrowerCreate),
        icon: const Icon(Icons.person_add_outlined, size: 20),
        label: const Text('New borrower'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSearchField(
            hint: 'Search name, phone, or reference no.',
            onChanged: (v) => ref
                .read(borrowerQueryProvider.notifier)
                .state = query.copyWith(search: v, page: 1),
          ),
          const SizedBox(height: AppSpacing.md),
          AppFilterPanel(
            filters: const [
              AppFilterOption(
                key: 'status',
                label: 'Status',
                options: ['active', 'inactive', 'blacklisted'],
              ),
            ],
            values: query.filters,
            onChanged: (v) => ref
                .read(borrowerQueryProvider.notifier)
                .state = query.copyWith(filters: v, page: 1),
            onClear: () => ref
                .read(borrowerQueryProvider.notifier)
                .state = const ListQuery(),
          ),
          list.when(
            loading: () => const AppSkeletonList(),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 300,
              onRetry: () => ref.invalidate(borrowerListProvider),
            ),
            data: (page) => page.items.isEmpty
                ? AppEmptyState(
                    title: 'No borrowers found',
                    message: query.search.isEmpty
                        ? 'Add your first borrower to get started.'
                        : 'No borrowers match "${query.search}".',
                    icon: Icons.people_outline,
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
                              _BorrowerTile(borrower: page.items[i]),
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
                        onPageChanged: (p) => ref
                            .read(borrowerQueryProvider.notifier)
                            .state = query.copyWith(page: p),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _BorrowerTile extends StatelessWidget {
  const _BorrowerTile({required this.borrower});

  final dynamic borrower;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: () => context.push(Routes.borrowerDetail(borrower.id)),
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
              child: Text(
                borrower.initials,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    borrower.fullName,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    [
                      borrower.referenceNo,
                      if (borrower.phone != null) borrower.phone,
                    ].join('  \u00b7  '),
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
                  '${borrower.activeLoans} active loan${borrower.activeLoans == 1 ? '' : 's'}',
                  style: theme.textTheme.labelMedium,
                ),
                Text(
                  Formatters.peso(borrower.totalOutstanding,
                      showCents: false),
                  style: theme.textTheme.titleSmall,
                ),
              ],
            ),
            Icon(Icons.chevron_right,
                size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
