import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_colors.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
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

class _ScheduleBody extends StatefulWidget {
  const _ScheduleBody({
    required this.loanId,
    required this.rows,
    required this.onRefresh,
  });

  final int loanId;
  final List<LoanSchedule> rows;
  final Future<void> Function() onRefresh;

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
    final rows = widget.rows.where((row) => row.balance <= 0.005).toList();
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
    final totalDue = widget.rows.fold<double>(
      0,
      (sum, row) => sum + row.amountDue,
    );
    final totalPaid = widget.rows.fold<double>(
      0,
      (sum, row) => sum + row.amountPaid,
    );
    final totalBalance = widget.rows.fold<double>(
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
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    _summaryRow(
                      context,
                      'Installments',
                      '${widget.rows.length}',
                    ),
                    _summaryRow(
                      context,
                      'Paid installments',
                      '${paidRows.length} of ${widget.rows.length}',
                    ),
                    _summaryRow(
                      context,
                      'Total due',
                      Formatters.peso(totalDue),
                    ),
                    _summaryRow(
                      context,
                      'Total paid',
                      Formatters.peso(totalPaid),
                    ),
                    _summaryRow(
                      context,
                      'Remaining balance',
                      Formatters.peso(totalBalance),
                      emphasize: true,
                    ),
                  ],
                ),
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
                  selectable: _tabs.index == 0,
                ),
                if (_tabs.index == 0) ...[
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
        if (_tabs.index == 0 && _amountControllers.isNotEmpty)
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
            _ScheduleTile(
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

  Widget _summaryRow(
    BuildContext context,
    String label,
    String value, {
    bool emphasize = false,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(label, style: theme.textTheme.labelMedium),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: emphasize
                  ? theme.textTheme.titleMedium
                  : theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleTile extends StatelessWidget {
  const _ScheduleTile({
    required this.row,
    required this.selectable,
    required this.selected,
    this.amountController,
    this.onSelected,
    this.onAmountChanged,
    this.onUseFullAmount,
  });

  final LoanSchedule row;
  final bool selectable;
  final bool selected;
  final TextEditingController? amountController;
  final ValueChanged<bool>? onSelected;
  final ValueChanged<String>? onAmountChanged;
  final VoidCallback? onUseFullAmount;

  String get _status {
    if (row.balance <= 0.005) return 'paid';
    if (row.isOverdue) return 'overdue';
    if (row.amountPaid > 0.005) return 'partial';
    return 'pending';
  }

  String? _amountError() {
    final value = double.tryParse(amountController?.text ?? '');
    if (value == null || value < 0.01) {
      return 'Enter an amount above zero.';
    }
    if (value > row.balance + 0.005) {
      return 'Maximum is ${Formatters.peso(row.balance)}.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isOverdue = row.isOverdue;

    return Container(
      color: isOverdue ? scheme.errorContainer.withValues(alpha: 0.28) : null,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (selectable)
                Checkbox(
                  value: selected,
                  onChanged: (value) => onSelected?.call(value ?? false),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  child: Icon(
                    Icons.check_circle_outline,
                    color: AppColors.successAccentFor(scheme.brightness),
                    size: 22,
                  ),
                ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Installment ${row.installmentNo}',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      'Due ${Formatters.date(row.dueDate)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              AppStatusBadge(status: _status),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 52, top: AppSpacing.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Scheduled ${Formatters.peso(row.amountDue)}',
                        style: theme.textTheme.labelMedium,
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        'Paid ${Formatters.peso(row.amountPaid)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Remaining',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      Formatters.peso(row.balance),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (selectable && selected && amountController != null) ...[
            const SizedBox(height: AppSpacing.md),
            Padding(
              padding: const EdgeInsets.only(left: 52),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Amount to apply',
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                      TextButton(
                        onPressed: onUseFullAmount,
                        child: const Text('Full amount'),
                      ),
                    ],
                  ),
                  TextField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}$'),
                      ),
                    ],
                    onChanged: onAmountChanged,
                    decoration: InputDecoration(
                      prefixText: '₱ ',
                      hintText: '0.00',
                      helperText:
                          'Up to ${Formatters.peso(row.balance)} for this installment.',
                      helperMaxLines: 2,
                      errorText: _amountError(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
