import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/utils/list_query.dart';
import 'package:lending_app/core/utils/validators.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_dialogs.dart';
import 'package:lending_app/core/widgets/app_entity_picker.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/schedule_installment_tile.dart';
import 'package:lending_app/features/collections/application/collection_providers.dart';
import 'package:lending_app/features/collections/data/collection_repository.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/features/loans/data/loan_repository.dart';
import 'package:lending_app/shared/models/loan.dart';
import 'package:lending_app/shared/models/payment.dart';

/// RecordPaymentPage — preview → allocation breakdown → confirm →
/// receipt. Payment is only posted after the server-side allocation
/// preview succeeds, and only after explicit user confirmation.
class RecordPaymentPage extends ConsumerStatefulWidget {
  const RecordPaymentPage({
    super.key,
    this.loanId,
    this.initialScheduleAllocations = const [],
  });

  /// Pre-selected loan (from `?loan=<id>`).
  final int? loanId;
  final List<SchedulePaymentAllocation> initialScheduleAllocations;

  @override
  ConsumerState<RecordPaymentPage> createState() => _RecordPaymentPageState();
}

class _RecordPaymentPageState extends ConsumerState<RecordPaymentPage> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  Loan? _loan;

  static const _methods = {
    'cash': 'Cash',
    'gcash': 'GCash',
    'bank_transfer': 'Bank transfer',
    'qrph': 'QR Ph',
    'check': 'Check',
  };

  String _method = 'cash';
  DateTime _paidAt = DateTime.now();

  PaymentAllocationPreview? _preview;
  int? _previewLoanId;
  double? _previewAmount;

  bool _previewing = false;
  bool _posting = false;
  bool _dirty = false;
  String? _error;
  final Map<int, TextEditingController> _installmentControllers = {};

  int? get _loanId => _loan?.id;
  double? get _amount => double.tryParse(_amountCtrl.text.replaceAll(',', ''));
  bool get _hasTargetedAllocations => _installmentControllers.isNotEmpty;
  double get _selectedScheduleTotal {
    var total = 0.0;
    for (final controller in _installmentControllers.values) {
      final amount = double.tryParse(controller.text);
      if (amount != null && amount > 0) total += amount;
    }
    return double.parse(total.toStringAsFixed(2));
  }

  List<SchedulePaymentAllocation> _allocationPayload(
    List<LoanSchedule> scheduleRows,
  ) {
    final installmentOrder = {
      for (final row in scheduleRows) row.id: row.installmentNo,
    };
    final entries = _installmentControllers.entries.toList()
      ..sort((a, b) {
        final orderComparison = (installmentOrder[a.key] ?? 1 << 30).compareTo(
          installmentOrder[b.key] ?? 1 << 30,
        );
        return orderComparison != 0 ? orderComparison : a.key.compareTo(b.key);
      });

    return [
      for (final entry in entries)
        if ((double.tryParse(entry.value.text) ?? 0) > 0)
          SchedulePaymentAllocation(
            scheduleId: entry.key,
            amount: double.parse(
              double.parse(entry.value.text).toStringAsFixed(2),
            ),
          ),
    ];
  }

  bool get _canPost =>
      _preview != null &&
      _previewLoanId == _loanId &&
      _previewAmount == _amount &&
      (!_hasTargetedAllocations || _preview!.scheduleAllocations.isNotEmpty);

  @override
  void initState() {
    super.initState();
    for (final allocation in widget.initialScheduleAllocations) {
      _installmentControllers[allocation.scheduleId] =
          _createInstallmentController(allocation.amount);
    }
    if (widget.loanId != null) _loadPreselectedLoan();
    for (final c in [_amountCtrl, _notesCtrl]) {
      c.addListener(() => _dirty = true);
    }
  }

  TextEditingController _createInstallmentController(double amount) {
    final controller = TextEditingController(text: amount.toStringAsFixed(2));
    controller.addListener(_onInstallmentAmountChanged);
    return controller;
  }

  void _onInstallmentAmountChanged() {
    if (!mounted) return;
    _dirty = true;
    _preview = null;
    _previewLoanId = null;
    _previewAmount = null;
    _updateTargetedAmount();
    setState(() {});
  }

  void _updateTargetedAmount() {
    if (!_hasTargetedAllocations) return;
    final total = _selectedScheduleTotal + (_loan?.outstandingPenalty ?? 0);
    _amountCtrl.text = total.toStringAsFixed(2);
  }

  Future<void> _loadPreselectedLoan() async {
    try {
      final loan = await ref.read(loanDetailProvider(widget.loanId!).future);
      if (mounted) {
        setState(() {
          _loan = loan;
          _updateTargetedAmount();
        });
        _dirty = false;
      }
    } on ApiException {
      // Leave unselected — the user can still pick a loan.
    }
  }

  Future<List<Loan>> _searchLoans(String query) async {
    final page = await ref
        .read(loanRepositoryProvider)
        .list(
          ListQuery(
            search: query,
            filters: const {'status': 'active,overdue,written_off'},
            sortDir: 'asc',
          ),
        );
    return page.items;
  }

  @override
  void dispose() {
    for (final c in [_amountCtrl, _notesCtrl]) {
      c.dispose();
    }
    for (final controller in _installmentControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _setInstallmentSelected(LoanSchedule row, bool selected) {
    if (selected) {
      _installmentControllers[row.id] ??= _createInstallmentController(
        row.balance,
      );
    } else {
      _installmentControllers.remove(row.id)?.dispose();
    }

    if (_installmentControllers.isEmpty) {
      _amountCtrl.clear();
    } else {
      _updateTargetedAmount();
    }
    _preview = null;
    _previewLoanId = null;
    _previewAmount = null;
    _dirty = true;
    setState(() {});
  }

  void _setFullInstallmentAmount(LoanSchedule row) {
    final controller = _installmentControllers[row.id];
    if (controller == null) return;
    controller.text = row.balance.toStringAsFixed(2);
  }

  void _selectAllInstallments(List<LoanSchedule> rows) {
    for (final row in rows) {
      if (row.balance > 0.005) {
        _installmentControllers[row.id] ??= _createInstallmentController(
          row.balance,
        );
      }
    }
    _updateTargetedAmount();
    _preview = null;
    _previewLoanId = null;
    _previewAmount = null;
    _dirty = true;
    setState(() {});
  }

  void _clearInstallmentSelections() {
    for (final controller in _installmentControllers.values) {
      controller.dispose();
    }
    _installmentControllers.clear();
    _amountCtrl.clear();
    _preview = null;
    _previewLoanId = null;
    _previewAmount = null;
    _dirty = true;
    setState(() {});
  }

  void _invalidatePreview() {
    if (_preview != null) {
      setState(() {
        _preview = null;
        _previewLoanId = null;
        _previewAmount = null;
      });
    }
  }

  bool _hasValidInstallmentSelections(List<LoanSchedule> scheduleRows) {
    if (!_hasTargetedAllocations) return true;
    final rowsById = {for (final row in scheduleRows) row.id: row};

    for (final entry in _installmentControllers.entries) {
      final amount = double.tryParse(entry.value.text);
      final row = rowsById[entry.key];
      if (amount == null || amount < 0.01) return false;
      if (scheduleRows.isNotEmpty && row == null) return false;
      if (row != null && amount > row.balance + 0.005) return false;
    }
    return true;
  }

  Future<void> _previewAllocation() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final scheduleRows =
        ref.read(loanScheduleProvider(_loanId!)).valueOrNull ??
        const <LoanSchedule>[];
    if (!_hasValidInstallmentSelections(scheduleRows)) {
      setState(() {
        _error =
            'Check the selected installment amounts. Each amount must be above zero and no more than its remaining balance.';
      });
      return;
    }
    setState(() {
      _previewing = true;
      _error = null;
    });
    try {
      final allocations = _allocationPayload(scheduleRows);
      final preview = await ref
          .read(collectionRepositoryProvider)
          .previewAllocation(
            loanId: _loanId!,
            amount: _amount!,
            scheduleAllocations: _hasTargetedAllocations ? allocations : null,
          );
      setState(() {
        if (_hasTargetedAllocations && preview.scheduleAllocations.isEmpty) {
          _preview = null;
          _previewLoanId = null;
          _previewAmount = null;
          _error =
              'The API server does not support selected installment payments yet. Update the backend before posting this payment.';
        } else {
          _preview = preview;
          _previewLoanId = _loanId;
          _previewAmount = _amount;
        }
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _previewing = false);
    }
  }

  Future<void> _post() async {
    if (!_canPost || _posting) return;
    final loanNo = ref.read(loanDetailProvider(_loanId!)).valueOrNull?.loanNo;
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Post payment?',
      message:
          'Post ${Formatters.peso(_amount)} to ${loanNo ?? 'loan #$_loanId'}?',
      confirmLabel: 'Post payment',
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _posting = true;
      _error = null;
    });
    try {
      final scheduleRows =
          ref.read(loanScheduleProvider(_loanId!)).valueOrNull ??
          const <LoanSchedule>[];
      final allocations = _allocationPayload(scheduleRows);
      final payment = await ref.read(collectionRepositoryProvider).record({
        'loan_id': _loanId,
        'amount': _amount,
        'method': _method,
        'paid_at': DateFormat('yyyy-MM-dd').format(_paidAt),
        'notes': _notesCtrl.text.trim(),
        if (_hasTargetedAllocations)
          'schedule_allocations': allocations
              .map((allocation) => allocation.toJson())
              .toList(),
      });
      _dirty = false;
      ref
        ..invalidate(paymentHistoryProvider)
        ..invalidate(collectionDueProvider)
        ..invalidate(collectionDashboardProvider)
        ..invalidate(loanDetailProvider(_loanId!))
        ..invalidate(loanScheduleProvider(_loanId!));
      if (mounted) context.go(Routes.paymentReceipt(payment.id));
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep the loan number handy for the confirmation dialog.
    final loanId = _loanId;
    if (loanId != null) ref.watch(loanDetailProvider(loanId));
    final scheduleAsync = loanId == null
        ? null
        : ref.watch(loanScheduleProvider(loanId));
    final scheduleRows = scheduleAsync?.valueOrNull ?? const <LoanSchedule>[];
    final scheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !_dirty) return;
        final discard = await UnsavedChangesGuard.confirmDiscard(context);
        if (discard && context.mounted) context.pop();
      },
      child: AppPageScaffold(
        title: 'Record payment',
        maxWidth: AppDimensions.formMaxWidth,
        child: Form(
          key: _formKey,
          onChanged: () => _dirty = true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 18,
                        color: scheme.onErrorContainer,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          _error!,
                          style: TextStyle(color: scheme.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              AppEntityPicker<Loan>(
                label: 'Loan',
                required: true,
                value: _loan,
                hint: 'Select loan',
                searchHint: 'Search loan no. or borrower',
                emptyLabel: 'No active, overdue, or written-off loans found',
                loader: _searchLoans,
                itemTitle: (l) => '${l.loanNo} · ${l.borrowerName}',
                itemSubtitle: (l) =>
                    'Balance ${Formatters.peso(l.outstandingTotal)}',
                itemTrailing: (l) => l.isOverdue
                    ? const Icon(Icons.warning_amber_outlined, size: 18)
                    : null,
                onChanged: (l) {
                  _invalidatePreview();
                  setState(() {
                    if (l.id != _loan?.id) {
                      for (final controller in _installmentControllers.values) {
                        controller.dispose();
                      }
                      _installmentControllers.clear();
                      _amountCtrl.clear();
                    }
                    _loan = l;
                    _dirty = true;
                  });
                },
                validator: (v) => v == null ? 'Loan is required' : null,
              ),
              if (loanId != null && scheduleAsync != null) ...[
                const SizedBox(height: AppSpacing.lg),
                _InstallmentSelectionCard(
                  schedule: scheduleAsync,
                  controllers: _installmentControllers,
                  onSelected: _setInstallmentSelected,
                  onUseFullAmount: _setFullInstallmentAmount,
                  onSelectAll: _selectAllInstallments,
                  onClear: _clearInstallmentSelections,
                  onRetry: () => ref.invalidate(loanScheduleProvider(loanId)),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                key: const ValueKey('payment-total-amount'),
                label: _hasTargetedAllocations ? 'Total payment' : 'Amount',
                required: true,
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                prefixIcon: Icons.payments_outlined,
                enabled: !_hasTargetedAllocations,
                onChanged: (_) => _invalidatePreview(),
                validator: (v) => Validators.amount(v, min: 0.01),
              ),
              if (_hasTargetedAllocations) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Calculated from the selected installments plus any outstanding penalties. Edit installment amounts above for partial payments.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _SelectedInstallmentsCard(
                  allocations: _allocationPayload(scheduleRows),
                  schedules: scheduleRows,
                  penalty: _loan?.outstandingPenalty ?? 0,
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              AppDropdown<String>(
                label: 'Payment method',
                required: true,
                value: _method,
                items: [
                  for (final entry in _methods.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) {
                    _dirty = true;
                    setState(() => _method = v);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              AppDatePicker(
                label: 'Payment date',
                required: true,
                value: _paidAt,
                lastDate: DateTime.now(),
                onChanged: (v) {
                  _dirty = true;
                  setState(() => _paidAt = v);
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Notes',
                controller: _notesCtrl,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: AppSpacing.xxl),
              AppSecondaryButton(
                label: 'Preview allocation',
                icon: Icons.calculate_outlined,
                loading: _previewing,
                expand: true,
                onPressed: _previewing ? null : _previewAllocation,
              ),
              if (_preview != null && _canPost) ...[
                const SizedBox(height: AppSpacing.lg),
                _AllocationCard(preview: _preview!),
              ],
              const SizedBox(height: AppSpacing.xxl),
              AppPrimaryButton(
                label: 'Post payment',
                icon: Icons.check_circle_outline,
                loading: _posting,
                expand: true,
                onPressed: _canPost && !_posting ? _post : null,
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }
}

class _InstallmentSelectionCard extends StatelessWidget {
  const _InstallmentSelectionCard({
    required this.schedule,
    required this.controllers,
    required this.onSelected,
    required this.onUseFullAmount,
    required this.onSelectAll,
    required this.onClear,
    required this.onRetry,
  });

  final AsyncValue<List<LoanSchedule>> schedule;
  final Map<int, TextEditingController> controllers;
  final void Function(LoanSchedule row, bool selected) onSelected;
  final void Function(LoanSchedule row) onUseFullAmount;
  final void Function(List<LoanSchedule> rows) onSelectAll;
  final VoidCallback onClear;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Installments', style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  'Select one or more unpaid installments. Leave all unchecked to use the usual oldest-first allocation.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          schedule.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'The installment schedule could not be loaded.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                  ),
                  TextButton(onPressed: onRetry, child: const Text('Retry')),
                ],
              ),
            ),
            data: (rows) {
              final unpaidRows =
                  rows.where((row) => row.balance > 0.005).toList()..sort(
                    (a, b) => a.installmentNo.compareTo(b.installmentNo),
                  );

              if (unpaidRows.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Text(
                    'All installments are paid.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                );
              }

              return Column(
                children: [
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        const Spacer(),
                        TextButton(
                          key: const ValueKey('select-all-installments'),
                          onPressed: () => onSelectAll(unpaidRows),
                          child: const Text('All unpaid'),
                        ),
                        if (controllers.isNotEmpty)
                          TextButton(
                            key: const ValueKey('clear-installment-selections'),
                            onPressed: onClear,
                            child: const Text('Clear'),
                          ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  for (var i = 0; i < unpaidRows.length; i++) ...[
                    ScheduleInstallmentTile(
                      row: unpaidRows[i],
                      selectable: true,
                      selected: controllers.containsKey(unpaidRows[i].id),
                      amountController: controllers[unpaidRows[i].id],
                      onSelected: (selected) =>
                          onSelected(unpaidRows[i], selected),
                      onUseFullAmount: () => onUseFullAmount(unpaidRows[i]),
                    ),
                    if (i < unpaidRows.length - 1) const Divider(height: 1),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _AllocationCard extends StatelessWidget {
  const _AllocationCard({required this.preview});

  final PaymentAllocationPreview preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Allocation preview', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          _row(context, 'Penalty', Formatters.peso(preview.penalty)),
          _row(context, 'Interest', Formatters.peso(preview.interest)),
          _row(context, 'Principal', Formatters.peso(preview.principal)),
          _row(context, 'Excess', Formatters.peso(preview.excess)),
          const Divider(height: AppSpacing.xl),
          _row(
            context,
            'Remaining balance after posting',
            Formatters.peso(preview.remainingBalance),
            emphasize: true,
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool emphasize = false,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: theme.textTheme.labelMedium),
          Text(
            value,
            style: emphasize
                ? theme.textTheme.titleSmall
                : theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _SelectedInstallmentsCard extends StatelessWidget {
  const _SelectedInstallmentsCard({
    required this.allocations,
    required this.schedules,
    required this.penalty,
  });

  final List<SchedulePaymentAllocation> allocations;
  final List<LoanSchedule> schedules;
  final double penalty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scheduleById = {
      for (final schedule in schedules) schedule.id: schedule,
    };
    final selectedTotal = allocations.fold<double>(
      0,
      (sum, allocation) => sum + allocation.amount,
    );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Installments to apply', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          for (final allocation in allocations)
            _allocationRow(
              context,
              allocation,
              scheduleById[allocation.scheduleId],
            ),
          const Divider(height: AppSpacing.lg),
          _row(
            context,
            'Selected installment total',
            Formatters.peso(selectedTotal),
          ),
          if (penalty > 0.005)
            _row(context, 'Outstanding penalties', Formatters.peso(penalty)),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.labelMedium)),
          Text(value, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }

  Widget _allocationRow(
    BuildContext context,
    SchedulePaymentAllocation allocation,
    LoanSchedule? schedule,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              schedule == null
                  ? 'Selected installment'
                  : 'Installment ${schedule.installmentNo} · ${Formatters.date(schedule.dueDate)}',
              style: theme.textTheme.bodySmall,
            ),
          ),
          Text(
            Formatters.peso(allocation.amount),
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
