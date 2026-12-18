import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/schedule_installment_tile.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/shared/models/loan.dart';
import 'package:lending_app/shared/models/payment.dart';

/// Full amortization schedule with separate pending and paid views.
class LoanSchedulePage extends ConsumerWidget {
  const LoanSchedulePage({super.key, required this.loanId});

  final int loanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schedule = ref.watch(loanScheduleProvider(loanId));
    final canRecordPayments =
        ref.watch(authControllerProvider).user?.can('payments.record') ?? false;
    return AppPageScaffold(
      title: 'Loan schedule',
      scrollable: false,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = constraints.maxWidth > 860
              ? (constraints.maxWidth - 860) / 2
              : 0.0;
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: schedule.when(
              loading: () => const Center(child: AppLoadingState(height: 300)),
              error: (e, _) => Center(
                child: AppErrorState(
                  message: e.toString(),
                  height: 300,
                  onRetry: () => ref.invalidate(loanScheduleProvider(loanId)),
                ),
              ),
              data: (rows) => rows.isEmpty
                  ? const Center(
                      child: AppEmptyState(
                        title: 'No schedule yet',
                        message:
                            'Installments appear once the loan is disbursed.',
                        icon: Icons.event_busy_outlined,
                        height: 300,
                      ),
                    )
                  : _ScheduleBody(
                      loanId: loanId,
                      rows: rows,
                      canRecordPayments: canRecordPayments,
                      onRefresh: () async {
                        ref.invalidate(loanScheduleProvider(loanId));
                        await ref.read(loanScheduleProvider(loanId).future);
                      },
                    ),
            ),
          );
        },
      ),
    );
  }
}

class _ScheduleOverviewCard extends StatelessWidget {
  const _ScheduleOverviewCard({
    required this.rows,
    required this.paidCount,
    required this.totalDue,
    required this.totalPaid,
    required this.totalBalance,
  });

  final List<LoanSchedule> rows;
  final int paidCount;
  final double totalDue;
  final double totalPaid;
  final double totalBalance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pendingRows = rows.where((row) => row.balance > 0.005).toList()
      ..sort((a, b) => a.installmentNo.compareTo(b.installmentNo));
    final nextRow = pendingRows.isEmpty ? null : pendingRows.first;
    final progress = totalDue <= 0
        ? 0.0
        : (totalPaid / totalDue).clamp(0.0, 1.0).toDouble();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Repayment progress',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$paidCount/${rows.length} paid',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Remaining balance', style: theme.textTheme.labelMedium),
          const SizedBox(height: AppSpacing.xxs),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                Formatters.peso(totalBalance),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${(progress * 100).round()}% of the scheduled amount has been paid',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _overviewMetric(
                    context,
                    'Total paid',
                    Formatters.peso(totalPaid),
                  ),
                ),
                Container(width: 1, height: 40, color: scheme.outlineVariant),
                Expanded(
                  child: _overviewMetric(
                    context,
                    'Scheduled',
                    Formatters.peso(totalDue),
                    center: true,
                  ),
                ),
                Container(width: 1, height: 40, color: scheme.outlineVariant),
                Expanded(
                  child: _overviewMetric(
                    context,
                    'Next due',
                    nextRow == null ? 'None' : Formatters.date(nextRow.dueDate),
                    alignEnd: true,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _overviewMetric(
    BuildContext context,
    String label,
    String value, {
    bool center = false,
    bool alignEnd = false,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final alignment = center
        ? CrossAxisAlignment.center
        : alignEnd
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;

    return Column(
      crossAxisAlignment: alignment,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _ScheduleBody extends StatefulWidget {
  const _ScheduleBody({
    required this.loanId,
    required this.rows,
    required this.onRefresh,
    required this.canRecordPayments,
  });

  final int loanId;
  final List<LoanSchedule> rows;
  final Future<void> Function() onRefresh;
  final bool canRecordPayments;

  @override
  State<_ScheduleBody> createState() => _ScheduleBodyState();
}

class _ScheduleBodyState extends State<_ScheduleBody>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final Map<int, TextEditingController> _amountControllers = {};

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this)..addListener(_onTabChanged);
  }

  @override
  void didUpdateWidget(covariant _ScheduleBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    final unpaidIds = widget.rows
        .where((row) => row.balance > 0.005)
        .map((row) => row.id)
        .toSet();
    for (final id in _amountControllers.keys.toList()) {
      if (!unpaidIds.contains(id)) {
        _amountControllers.remove(id)?.dispose();
      }
    }
  }

  @override
  void dispose() {
    _tabs
      ..removeListener(_onTabChanged)
      ..dispose();
    for (final controller in _amountControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  List<LoanSchedule> get _pendingRows {
    final rows = widget.rows.where((row) => row.balance > 0.005).toList();
    rows.sort((a, b) => a.installmentNo.compareTo(b.installmentNo));
    return rows;
  }

  List<LoanSchedule> get _paidRows {
    final rows = widget.rows
        .where((row) => row.balance <= 0.005 && !row.isRestructured)
        .toList();
    rows.sort((a, b) => a.installmentNo.compareTo(b.installmentNo));
    return rows;
  }

  List<LoanSchedule> get _allRows {
    final rows = List<LoanSchedule>.of(widget.rows);
    rows.sort((a, b) => a.installmentNo.compareTo(b.installmentNo));
    return rows;
  }

  void _onTabChanged() {
    if (!_tabs.indexIsChanging && mounted) {
      setState(() {});
    }
  }

  void _setSelected(LoanSchedule row, bool selected) {
    if (selected) {
      _amountControllers[row.id] = TextEditingController(
        text: row.balance.toStringAsFixed(2),
      );
    } else {
      _amountControllers.remove(row.id)?.dispose();
    }
    setState(() {});
  }

  void _setFullAmount(LoanSchedule row) {
    final controller = _amountControllers[row.id];
    if (controller == null) return;
    controller.text = row.balance.toStringAsFixed(2);
    setState(() {});
  }

  double _selectedAmount() {
    var total = 0.0;
    for (final controller in _amountControllers.values) {
      final amount = double.tryParse(controller.text);
      if (amount != null && amount > 0) {
        total += amount;
      }
    }
    return double.parse(total.toStringAsFixed(2));
  }

  bool _canContinue(List<LoanSchedule> pendingRows) {
    if (_amountControllers.isEmpty) return false;
    final pendingById = {for (final row in pendingRows) row.id: row};
    for (final entry in _amountControllers.entries) {
      final row = pendingById[entry.key];
      final amount = double.tryParse(entry.value.text);
      if (row == null ||
          amount == null ||
          amount < 0.01 ||
          amount > row.balance + 0.005) {
        return false;
      }
    }
    return true;
  }

  List<SchedulePaymentAllocation> _allocations(List<LoanSchedule> pendingRows) {
    final pendingById = {for (final row in pendingRows) row.id: row};
    final selected = _amountControllers.entries
        .where((entry) => pendingById.containsKey(entry.key))
        .map((entry) {
          final amount = double.parse(entry.value.text);
          return SchedulePaymentAllocation(
            scheduleId: entry.key,
            amount: double.parse(amount.toStringAsFixed(2)),
          );
        })
        .toList();
    selected.sort(
      (a, b) => pendingById[a.scheduleId]!.installmentNo.compareTo(
        pendingById[b.scheduleId]!.installmentNo,
      ),
    );
    return selected;
  }

  void _continueToPayment(List<LoanSchedule> pendingRows) {
    context.push(
      Routes.recordPaymentForLoan(widget.loanId),
      extra: _allocations(pendingRows),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingRows = _pendingRows;
    final paidRows = _paidRows;
    final activeRows = switch (_tabs.index) {
      0 => pendingRows,
      1 => paidRows,
      _ => _allRows,
    };
    final activeRowsForTotals = widget.rows
        .where((row) => !row.isRestructured)
        .toList();
    final totalDue = activeRowsForTotals.fold<double>(
      0,
      (sum, row) => sum + row.amountDue,
    );
    final totalPaid = activeRowsForTotals.fold<double>(
      0,
      (sum, row) => sum + row.amountPaid,
    );
    final totalBalance = activeRowsForTotals.fold<double>(
      0,
      (sum, row) => sum + row.balance,
    );
    final selectedAmount = _selectedAmount();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pagePadding,
            AppSpacing.pagePadding,
            AppSpacing.pagePadding,
            AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ScheduleOverviewCard(
                rows: widget.rows,
                paidCount: paidRows.length,
                totalDue: totalDue,
                totalPaid: totalPaid,
                totalBalance: totalBalance,
              ),
              const SizedBox(height: AppSpacing.lg),
              Container(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: TabBar(
                  controller: _tabs,
                  labelColor: scheme.primary,
                  unselectedLabelColor: scheme.onSurfaceVariant,
                  indicatorColor: scheme.primary,
                  tabs: [
                    Tab(text: 'Pending (${pendingRows.length})'),
                    Tab(text: 'Paid (${paidRows.length})'),
                    Tab(text: 'All (${widget.rows.length})'),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: widget.onRefresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pagePadding,
                0,
                AppSpacing.pagePadding,
                AppSpacing.pagePadding,
              ),
              children: [
                _scheduleList(
                  context,
                  activeRows,
                  selectable: widget.canRecordPayments && _tabs.index == 0,
                ),
                if (widget.canRecordPayments && _tabs.index == 0) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Select one or more pending installments. You can reduce each amount for a partial payment.',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (widget.canRecordPayments &&
            _tabs.index == 0 &&
            _amountControllers.isNotEmpty)
          Container(
            decoration: BoxDecoration(
              color: scheme.surface,
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pagePadding,
              AppSpacing.sm,
              AppSpacing.pagePadding,
              AppSpacing.sm,
            ),
            child: _selectionSummary(context, pendingRows, selectedAmount),
          ),
      ],
    );
  }

  Widget _scheduleList(
    BuildContext context,
    List<LoanSchedule> rows, {
    required bool selectable,
  }) {
    final scheme = Theme.of(context).colorScheme;
    if (rows.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Center(
          child: Text(
            selectable
                ? 'All installments are paid.'
                : 'No paid installments yet.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            ScheduleInstallmentTile(
              row: rows[i],
              selectable: selectable,
              selected: _amountControllers.containsKey(rows[i].id),
              amountController: _amountControllers[rows[i].id],
              onSelected: selectable
                  ? (selected) => _setSelected(rows[i], selected)
                  : null,
              onAmountChanged: selectable ? (_) => setState(() {}) : null,
              onUseFullAmount: selectable
                  ? () => _setFullAmount(rows[i])
                  : null,
            ),
            if (i < rows.length - 1) const Divider(height: 1),
          ],
        ],
      ),
    );
  }

  Widget _selectionSummary(
    BuildContext context,
    List<LoanSchedule> pendingRows,
    double amount,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final canContinue = _canContinue(pendingRows);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.playlist_add_check, color: scheme.onPrimaryContainer),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '${_amountControllers.length} installment${_amountControllers.length == 1 ? '' : 's'} selected',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
              Text(
                Formatters.peso(amount),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Outstanding penalties, if any, are included in the payment total on the next screen.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            key: const ValueKey('pay-selected-installments'),
            onPressed: canContinue
                ? () => _continueToPayment(pendingRows)
                : null,
            icon: const Icon(Icons.arrow_forward),
            label: const Text('Continue to payment'),
          ),
        ],
      ),
    );
  }
}
