import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/utils/validators.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_dialogs.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/features/loans/data/loan_repository.dart';
import 'package:lending_app/shared/models/loan.dart';

/// LoanRestructurePage — current terms summary plus new term / rate
/// and a required reason. Posts after a confirmation dialog.
class LoanRestructurePage extends ConsumerStatefulWidget {
  const LoanRestructurePage({super.key, required this.loanId});

  final int loanId;

  @override
  ConsumerState<LoanRestructurePage> createState() =>
      _LoanRestructurePageState();
}

class _LoanRestructurePageState extends ConsumerState<LoanRestructurePage> {
  static const _termOptions = [6, 12, 18, 24, 36];

  final _formKey = GlobalKey<FormState>();
  final _rate = TextEditingController();
  final _reason = TextEditingController();

  int? _term;
  bool _saving = false;
  bool _prefilled = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_rate, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(Loan loan) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final confirm = await AppConfirmationDialog.show(
      context,
      title: 'Restructure loan',
      message: 'Restructure ${loan.loanNo} with the new terms?',
      confirmLabel: 'Restructure',
    );
    if (!confirm || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(loanRepositoryProvider).restructure(widget.loanId, {
        'term_months': _term,
        'interest_rate': double.parse(_rate.text.replaceAll('%', '')),
        'reason': _reason.text.trim(),
      });
      ref.invalidate(loanDetailProvider(widget.loanId));
      ref.invalidate(loanScheduleProvider(widget.loanId));
      ref.invalidate(loanListProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loan restructured')),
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
      title: 'Restructure loan',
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
            _rate.text = loan.interestRate.toString();
            if (_termOptions.contains(loan.termMonths)) {
              _term = loan.termMonths;
            }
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
          // ── Current terms ─────────────────────────────────────────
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
                _row(context, 'Product', loan.productName),
                _row(context, 'Principal', Formatters.peso(loan.principal)),
                _row(
                  context,
                  'Current rate',
                  Formatters.percent(loan.interestRate / 100),
                ),
                _row(context, 'Current term', '${loan.termMonths} months'),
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

          AppDropdown<int>(
            label: 'New term (months)',
            required: true,
            value: _term,
            hint: 'Select term',
            items: const [
              DropdownMenuItem(value: 6, child: Text('6 months')),
              DropdownMenuItem(value: 12, child: Text('12 months')),
              DropdownMenuItem(value: 18, child: Text('18 months')),
              DropdownMenuItem(value: 24, child: Text('24 months')),
              DropdownMenuItem(value: 36, child: Text('36 months')),
            ],
            onChanged: (v) => setState(() => _term = v),
            validator: (v) => v == null ? 'New term is required' : null,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            label: 'New interest rate (%)',
            required: true,
            controller: _rate,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            prefixIcon: Icons.percent,
            validator: Validators.rate,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            label: 'Reason',
            required: true,
            controller: _reason,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            validator: (v) => Validators.required(v, 'Reason'),
          ),
          const SizedBox(height: AppSpacing.xxl),
          AppPrimaryButton(
            label: 'Restructure loan',
            icon: Icons.autorenew,
            loading: _saving,
            expand: true,
            onPressed: _saving ? null : () => _save(loan),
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
