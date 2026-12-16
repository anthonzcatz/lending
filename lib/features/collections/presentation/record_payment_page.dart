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
  const RecordPaymentPage({super.key, this.loanId});

  /// Pre-selected loan (from `?loan=<id>`).
  final int? loanId;

  @override
  ConsumerState<RecordPaymentPage> createState() =>
      _RecordPaymentPageState();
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

  int? get _loanId => _loan?.id;
  double? get _amount =>
      double.tryParse(_amountCtrl.text.replaceAll(',', ''));

  bool get _canPost =>
      _preview != null &&
      _previewLoanId == _loanId &&
      _previewAmount == _amount;

  @override
  void initState() {
    super.initState();
    if (widget.loanId != null) _loadPreselectedLoan();
    for (final c in [_amountCtrl, _notesCtrl]) {
      c.addListener(() => _dirty = true);
    }
  }

  Future<void> _loadPreselectedLoan() async {
    try {
      final loan = await ref
          .read(loanRepositoryProvider)
          .detail(widget.loanId!);
      if (mounted) setState(() => _loan = loan);
    } on ApiException {
      // Leave unselected — the user can still pick a loan.
    }
  }

  Future<List<Loan>> _searchLoans(String query) async {
    final page = await ref.read(loanRepositoryProvider).list(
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
    super.dispose();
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

  Future<void> _previewAllocation() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _previewing = true;
      _error = null;
    });
    try {
      final preview = await ref
          .read(collectionRepositoryProvider)
          .previewAllocation(loanId: _loanId!, amount: _amount!);
      setState(() {
        _preview = preview;
        _previewLoanId = _loanId;
        _previewAmount = _amount;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _previewing = false);
    }
  }

  Future<void> _post() async {
    if (!_canPost || _posting) return;
    final loanNo = ref
        .read(loanDetailProvider(_loanId!))
        .valueOrNull
        ?.loanNo;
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
      final payment =
          await ref.read(collectionRepositoryProvider).record({
        'loan_id': _loanId,
        'amount': _amount,
        'method': _method,
        'paid_at': DateFormat('yyyy-MM-dd').format(_paidAt),
        'notes': _notesCtrl.text.trim(),
      });
      _dirty = false;
      ref
        ..invalidate(paymentHistoryProvider)
        ..invalidate(collectionDueProvider)
        ..invalidate(collectionDashboardProvider);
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
                      Icon(Icons.error_outline,
                          size: 18, color: scheme.onErrorContainer),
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
                    ? const Icon(
                        Icons.warning_amber_outlined,
                        size: 18,
                      )
                    : null,
                onChanged: (l) {
                  _invalidatePreview();
                  setState(() {
                    _loan = l;
                    _dirty = true;
                  });
                },
                validator: (v) => v == null ? 'Loan is required' : null,
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Amount',
                required: true,
                controller: _amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                prefixIcon: Icons.payments_outlined,
                onChanged: (_) => _invalidatePreview(),
                validator: (v) => Validators.amount(v, min: 0.01),
              ),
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

  Widget _row(BuildContext context, String label, String value,
      {bool emphasize = false}) {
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
