import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/utils/idempotency.dart';
import 'package:lending_app/core/utils/validators.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_dialogs.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/features/loans/data/loan_repository.dart';
import 'package:lending_app/shared/models/loan.dart';

/// LoanSettlementPage — outstanding totals, settlement amount and
/// payment method, then a confirmation before posting the payoff.
class LoanSettlementPage extends ConsumerStatefulWidget {
  const LoanSettlementPage({super.key, required this.loanId});

  final int loanId;

  @override
  ConsumerState<LoanSettlementPage> createState() =>
      _LoanSettlementPageState();
}

class _LoanSettlementPageState extends ConsumerState<LoanSettlementPage> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();

  String _method = 'cash';
  bool _saving = false;
  bool _prefilled = false;
  String? _error;
  String? _idempotencyKey;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => _idempotencyKey = null);
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _settle(Loan loan) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = double.parse(_amount.text.replaceAll(',', ''));
    final confirm = await AppConfirmationDialog.show(
      context,
      title: 'Settle loan',
      message: 'Settle ${loan.loanNo} for ${Formatters.peso(amount)}?',
      confirmLabel: 'Settle',
    );
    if (!confirm || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      _idempotencyKey ??= newIdempotencyKey('settle');
      await ref.read(loanRepositoryProvider).settle(
        widget.loanId,
        amount: amount,
        method: _method,
        idempotencyKey: _idempotencyKey,
      );
      ref.invalidate(loanDetailProvider(widget.loanId));
      ref.invalidate(loanScheduleProvider(widget.loanId));
      ref.invalidate(loanListProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loan settled')),
      );
      context.go(Routes.loanDetail(widget.loanId));
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(loanDetailProvider(widget.loanId));
    return AppPageScaffold(
      title: 'Loan settlement',
      maxWidth: AppDimensions.formMaxWidth,
      onRefresh: () async =>
          ref.invalidate(loanDetailProvider(widget.loanId)),
      child: detail.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () =>
              ref.invalidate(loanDetailProvider(widget.loanId)),
        ),
        data: (loan) {
          if (!_prefilled) {
            _amount.text = loan.outstandingTotal.toStringAsFixed(2);
            _prefilled = true;
          }
          return _buildBody(context, loan);
        },
      ),
    );
  }

  Widget _buildBody(BuildContext context, Loan loan) {
    final scheme = Theme.of(context).colorScheme;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            Text(
              _error!,
              style: TextStyle(color: scheme.error),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          // ── Outstanding totals ──────────────────────────────────
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              children: [
                _row(context, 'Loan', loan.loanNo),
                _row(context, 'Borrower', loan.borrowerName),
                _row(
                  context,
                  'Outstanding principal',
                  Formatters.peso(loan.outstandingPrincipal),
                ),
                _row(
                  context,
                  'Outstanding interest',
                  Formatters.peso(loan.outstandingInterest),
                ),
                _row(
                  context,
                  'Outstanding penalty',
                  Formatters.peso(loan.outstandingPenalty),
                ),
                _row(
                  context,
                  'Total outstanding',
                  Formatters.peso(loan.outstandingTotal),
                  emphasize: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),

          AppTextField(
            label: 'Settlement amount',
            required: true,
            controller: _amount,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            prefixIcon: Icons.payments_outlined,
            validator: (v) => Validators.amount(
              v,
              min: 0.01,
              max: loan.outstandingTotal,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          AppDropdown<String>(
            label: 'Payment method',
            required: true,
            value: _method,
            items: const [
              DropdownMenuItem(value: 'cash', child: Text('Cash')),
              DropdownMenuItem(value: 'gcash', child: Text('GCash')),
              DropdownMenuItem(
                value: 'bank_transfer',
                child: Text('Bank transfer'),
              ),
              DropdownMenuItem(value: 'qrph', child: Text('QRPh')),
            ],
            onChanged: (v) => setState(() {
              _method = v ?? 'cash';
              _idempotencyKey = null;
            }),
            validator: (v) => v == null ? 'Method is required' : null,
          ),
          const SizedBox(height: AppSpacing.xxl),
          AppPrimaryButton(
            label: 'Settle loan',
            icon: Icons.handshake_outlined,
            loading: _saving,
            expand: true,
            onPressed: _saving ? null : () => _settle(loan),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value,
      {bool emphasize = false}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(label, style: theme.textTheme.labelMedium),
          ),
          Expanded(
            child: Text(
              value,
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
