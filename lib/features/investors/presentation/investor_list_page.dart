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
import 'package:lending_app/features/investors/application/investor_providers.dart';
import 'package:lending_app/features/investors/presentation/investor_form_dialog.dart';
import 'package:lending_app/shared/models/investor.dart';

/// InvestorListPage — search (debounced), status filter, pagination,
/// pull-to-refresh, empty/error/retry states. Read-only list (the API
/// manages investor records); tapping a row opens the detail page.
class InvestorListPage extends ConsumerWidget {
  const InvestorListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(investorQueryProvider);
    final list = ref.watch(investorListProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Investors',
      maxWidth: 900,
      floatingAction: FloatingActionButton.extended(
        onPressed: () async {
          final created = await showDialog<bool>(
            context: context,
            builder: (_) => const InvestorFormDialog(),
          );
          if (created == true) ref.invalidate(investorListProvider);
        },
        icon: const Icon(Icons.person_add_outlined, size: 20),
        label: const Text('New investor'),
      ),
      onRefresh: () async {
        ref.invalidate(investorListProvider);
        await ref.read(investorListProvider.future);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSearchField(
            hint: 'Search investors',
            onChanged: (v) => ref
                .read(investorQueryProvider.notifier)
                .state = query.copyWith(search: v, page: 1),
          ),
          const SizedBox(height: AppSpacing.md),
          AppFilterPanel(
            filters: const [
              AppFilterOption(
                key: 'status',
                label: 'Status',
                options: ['active', 'inactive'],
              ),
            ],
            values: query.filters,
            onChanged: (v) => ref
                .read(investorQueryProvider.notifier)
                .state = query.copyWith(filters: v, page: 1),
            onClear: () => ref
                .read(investorQueryProvider.notifier)
                .state = const ListQuery(),
          ),
          list.when(
            loading: () => const AppLoadingState(height: 300),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 300,
              onRetry: () => ref.invalidate(investorListProvider),
            ),
            data: (page) => page.items.isEmpty
                ? AppEmptyState(
                    title: 'No investors found',
                    message: query.search.isEmpty
                        ? 'Add your first investor with the button below.'
                        : 'No investors match "${query.search}".',
                    icon: Icons.pie_chart_outline,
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
                              _InvestorTile(investor: page.items[i]),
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
                            .read(investorQueryProvider.notifier)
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

class _InvestorTile extends StatelessWidget {
  const _InvestorTile({required this.investor});

  final Investor investor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: () => context.push(Routes.investorDetail(investor.id)),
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
                investor.name.isEmpty
                    ? '?'
                    : investor.name[0].toUpperCase(),
                style: TextStyle(
                  fontSize: 14,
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
                    investor.name,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${investor.sharePercent.toStringAsFixed(1)}% share',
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
                  Formatters.peso(investor.totalCapital, showCents: false),
                  style: theme.textTheme.titleSmall,
                ),
                AppStatusBadge(status: investor.status),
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
