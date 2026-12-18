import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/api_date.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/utils/list_query.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_filter_panel.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import '../../../core/widgets/app_skeleton.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';
import 'package:lending_app/features/collections/application/collection_providers.dart';
import 'package:lending_app/shared/models/payment.dart';

/// CollectionListPage — accounts due for collection: debounced search,
/// due-window filter, pagination, pull-to-refresh and a per-row
/// "record payment" shortcut.
class CollectionListPage extends ConsumerWidget {
  const CollectionListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(collectionQueryProvider);
    final list = ref.watch(collectionDueProvider);
    final scheme = Theme.of(context).colorScheme;
    final canRecordPayments =
        ref.watch(authControllerProvider).user?.can('payments.record') ?? false;

    return AppPageScaffold(
      title: 'Due for collection',
      maxWidth: 900,
      onRefresh: () async {
        ref.invalidate(collectionDueProvider);
        await ref.read(collectionDueProvider.future);
      },
      floatingAction: canRecordPayments
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Routes.recordPayment),
              icon: const Icon(Icons.add_card_outlined, size: 20),
              label: const Text('Record payment'),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSearchField(
            hint: 'Search borrower or loan no.',
            onChanged: (v) => ref.read(collectionQueryProvider.notifier).state =
                query.copyWith(search: v, page: 1),
          ),
          const SizedBox(height: AppSpacing.md),
          AppFilterPanel(
            filters: const [
              AppFilterOption(
                key: 'due',
                label: 'Due',
                options: ['today', 'this_week', 'overdue', 'all'],
              ),
            ],
            values: query.filters,
            onChanged: (v) => ref.read(collectionQueryProvider.notifier).state =
                query.copyWith(filters: v, page: 1),
            onClear: () => ref.read(collectionQueryProvider.notifier).state =
                const ListQuery(),
          ),
          list.when(
            loading: () => const AppSkeletonList(),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 300,
              onRetry: () => ref.invalidate(collectionDueProvider),
            ),
            data: (page) => page.items.isEmpty
                ? AppEmptyState(
                    title: 'No accounts due',
                    message: query.search.isEmpty
                        ? 'Nothing is due for collection right now.'
                        : 'No due accounts match "${query.search}".',
                    icon: Icons.fact_check_outlined,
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
                              _DueTile(row: page.items[i], canRecordPayments: canRecordPayments),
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
                            ref.read(collectionQueryProvider.notifier).state =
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

class _DueTile extends StatelessWidget {
  const _DueTile({required this.row, required this.canRecordPayments});

  final Map<String, dynamic> row;
  final bool canRecordPayments;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final borrower = _str(row, const ['borrower_name', 'borrower', 'name']);
    final loanNo = _str(row, const ['loan_no', 'loan', 'reference_no']);
    final loanId = _id(row, const ['loan_id']);
    final scheduleId = _id(row, const ['id', 'schedule_id']);
    final dueDate = _date(row, const ['due_date', 'due', 'next_due_date']);
    final amountDue = _amt(row, const ['amount_due', 'due_amount', 'amount']);
    final daysOverdue = _id(row, const ['days_overdue', 'days_late']);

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
                  if (loanNo.isNotEmpty)
                    Text(
                      loanNo,
                      style: theme.textTheme.labelMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  Text(
                    'Due ${Formatters.date(dueDate)}',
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
                  Formatters.peso(amountDue),
                  style: theme.textTheme.titleSmall,
                ),
                if (daysOverdue > 0) _DaysOverdue(days: daysOverdue),
              ],
            ),
            if (canRecordPayments)
              AppIconButton(
                icon: Icons.add_card_outlined,
                tooltip: 'Record payment',
                onPressed: loanId == 0
                  ? null
                  : () => context.push(
                      Routes.recordPaymentForLoan(loanId),
                      extra: scheduleId > 0 && amountDue > 0
                          ? [
                              SchedulePaymentAllocation(
                                scheduleId: scheduleId,
                                amount: amountDue,
                              ),
                            ]
                          : null,
                    ),
            ),
            Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

class _DaysOverdue extends StatelessWidget {
  const _DaysOverdue({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxs),
      child: Text(
        '$days day${days == 1 ? '' : 's'} overdue',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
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

DateTime? _date(Map<String, dynamic> row, List<String> keys) {
  for (final key in keys) {
    final v = row[key];
    if (v is String) {
      final parsed = parseApiDate(v);
      if (parsed != null) return parsed;
    }
  }
  return null;
}
