import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_filter_panel.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_skeleton.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/collections/application/collection_providers.dart';
import 'package:lending_app/shared/models/promise_to_pay.dart';

/// PromiseListPage — collector promise-to-pay worklist. Filterable
/// by status (open/kept/broken) and due window (today/overdue/
/// upcoming). Broken promises surface first for follow-up.
class PromiseListPage extends ConsumerWidget {
  const PromiseListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(promiseQueryProvider);
    final list = ref.watch(promiseListProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Promises to pay',
      maxWidth: 900,
      onRefresh: () async {
        ref.invalidate(promiseListProvider);
        await ref.read(promiseListProvider.future);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppFilterPanel(
            filters: const [
              AppFilterOption(
                key: 'status',
                label: 'Status',
                options: ['all', 'open', 'kept', 'broken'],
              ),
              AppFilterOption(
                key: 'due',
                label: 'Due',
                options: ['today', 'overdue', 'upcoming'],
              ),
            ],
            values: query.filters,
            onChanged: (v) => ref
                .read(promiseQueryProvider.notifier)
                .state = query.copyWith(filters: v, page: 1),
          ),
          const SizedBox(height: AppSpacing.md),
          list.when(
            loading: () => const AppSkeletonList(),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 300,
              onRetry: () => ref.invalidate(promiseListProvider),
            ),
            data: (page) {
              if (page.items.isEmpty) {
                return const AppEmptyState(
                  title: 'No promises found',
                  message: 'Log promises from the loan detail page.',
                  icon: Icons.handshake_outlined,
                  height: 300,
                );
              }
              return Column(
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
                          _PromiseTile(promise: page.items[i]),
                          if (i < page.items.length - 1)
                            const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppPagination(
                    page: page.page,
                    lastPage: page.lastPage,
                    total: page.total,
                    onPageChanged: (p) => ref
                        .read(promiseQueryProvider.notifier)
                        .state = query.copyWith(page: p),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PromiseTile extends StatelessWidget {
  const _PromiseTile({required this.promise});

  final PromiseToPay promise;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final overdueBy = promise.isOpen &&
            promise.promisedDate
                .isBefore(DateTime.now().subtract(const Duration(days: 1)))
        ? DateTime.now().difference(promise.promisedDate).inDays
        : 0;

    return ListTile(
      onTap: () => context.push(Routes.collectionDetail(promise.loanId)),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          promise.status == 'kept'
              ? Icons.check_circle_outline
              : promise.status == 'broken'
                  ? Icons.cancel_outlined
                  : Icons.handshake_outlined,
          size: 20,
          color: scheme.onPrimaryContainer,
        ),
      ),
      title: Text(promise.borrowerName, style: theme.textTheme.bodyMedium),
      subtitle: Text(
        '${promise.loanNo} · promised ${Formatters.date(promise.promisedDate)}'
        '${promise.amount != null ? ' · ${Formatters.peso(promise.amount!)}' : ''}'
        '${overdueBy > 0 ? ' · $overdueBy d late' : ''}',
        style: theme.textTheme.bodySmall,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: AppStatusBadge(status: promise.status),
    );
  }
}
