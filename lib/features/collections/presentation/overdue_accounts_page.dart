import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_colors.dart';
import 'package:lending_app/core/theme/app_radius.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';
import 'package:lending_app/features/collections/application/collection_providers.dart';

/// OverdueAccountsPage — delinquent loans sorted worst-first, with a
/// severity badge driven by days overdue (danger >30, warning >7).
class OverdueAccountsPage extends ConsumerWidget {
  const OverdueAccountsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(overdueQueryProvider);
    final list = ref.watch(overdueListProvider);
    final scheme = Theme.of(context).colorScheme;
    final canRecordPayments =
        ref.watch(authControllerProvider).user?.can('payments.record') ?? false;

    final compact = layoutClassFor(MediaQuery.sizeOf(context).width) ==
        LayoutClass.compact;

    return AppPageScaffold(
      title: 'Overdue accounts',
      maxWidth: 900,
      floatingAction: compact && canRecordPayments
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Routes.recordPayment),
              icon: const Icon(Icons.add_card_outlined, size: 20),
              label: const Text('Record payment'),
            )
          : null,
      onRefresh: () async {
        ref.invalidate(overdueListProvider);
        await ref.read(overdueListProvider.future);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSearchField(
            hint: 'Search borrower or loan no.',
            onChanged: (v) => ref
                .read(overdueQueryProvider.notifier)
                .state = query.copyWith(search: v, page: 1),
          ),
          const SizedBox(height: AppSpacing.md),
          list.when(
            loading: () => const AppLoadingState(height: 300),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 300,
              onRetry: () => ref.invalidate(overdueListProvider),
            ),
            data: (page) {
              // Client-side: worst delinquency first.
              final items = [...page.items]..sort(
                  (a, b) => _id(b, const ['days_overdue', 'days_late'])
                      .compareTo(
                          _id(a, const ['days_overdue', 'days_late'])),
                );
              if (items.isEmpty) {
                return AppEmptyState(
                  title: 'No overdue accounts',
                  message: query.search.isEmpty
                      ? 'All accounts are in good standing.'
                      : 'No overdue accounts match "${query.search}".',
                  icon: Icons.verified_outlined,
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
                        for (var i = 0; i < items.length; i++) ...[
                          _OverdueTile(row: items[i]),
                          if (i < items.length - 1)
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
                        .read(overdueQueryProvider.notifier)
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

class _OverdueTile extends StatelessWidget {
  const _OverdueTile({required this.row});

  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final borrower = _str(row, const ['borrower_name', 'borrower', 'name']);
    final loanNo = _str(row, const ['loan_no', 'loan', 'reference_no']);
    final collector = _str(row, const ['collector', 'collector_name']);
    final loanId = _id(row, const ['loan_id']);
    final days = _id(row, const ['days_overdue', 'days_late']);
    final amount =
        _amt(row, const ['overdue_amount', 'amount_overdue', 'amount_due']);

    return InkWell(
      onTap: loanId == 0
          ? null
          : () => context.push(Routes.collectionDetail(loanId)),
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
                    borrower.isEmpty ? 'Borrower' : borrower,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    [
                      if (loanNo.isNotEmpty) loanNo,
                      if (collector.isNotEmpty) collector,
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
                  Formatters.peso(amount),
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xxs),
                _DaysBadge(days: days),
              ],
            ),
            const SizedBox(width: AppSpacing.xs),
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

class _DaysBadge extends StatelessWidget {
  const _DaysBadge({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = days > 30
        ? scheme.error
        : days > 7
            ? AppColors.warningAccentFor(scheme.brightness)
            : scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.xxs + 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.chipRadius,
      ),
      child: Text(
        '$days day${days == 1 ? '' : 's'} overdue',
        style: TextStyle(
          fontFamily: 'WorkSans',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
          color: color,
        ),
      ),
    );
  }
}

// ── Defensive row readers (API rows are schedule-level maps) ───────

String _str(Map<String, dynamic> row, List<String> keys) {
  for (final key in keys) {
    final v = row[key];
    if (v == null) continue;
    final s = v is Map ? v['name']?.toString() ?? '' : v.toString();
    if (s.isNotEmpty) return s;
  }
  return '';
}

int _id(Map<String, dynamic> row, List<String> keys) {
  for (final key in keys) {
    final v = row[key];
    if (v is num) return v.toInt();
    if (v is String) {
      final parsed = int.tryParse(v);
      if (parsed != null) return parsed;
    }
    if (v is Map) {
      final inner = v['id'];
      if (inner is num) return inner.toInt();
    }
  }
  return 0;
}

double _amt(Map<String, dynamic> row, List<String> keys) {
  for (final key in keys) {
    final v = row[key];
    if (v is num) return v.toDouble();
    if (v is String) {
      final parsed = double.tryParse(v.replaceAll(',', ''));
      if (parsed != null) return parsed;
    }
  }
  return 0;
}
