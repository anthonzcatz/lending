import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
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
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/features/loans/data/loan_repository.dart';
import 'package:lending_app/shared/models/loan.dart';

/// LoanApplicationPage — validated form for a new loan application.
/// Confirmation dialog before posting, duplicate-submit prevention
/// and unsaved-change guard per spec.
class LoanApplicationPage extends ConsumerStatefulWidget {
  const LoanApplicationPage({super.key, this.borrowerId});

  /// Optional borrower preselect (e.g. from the borrower detail page).
  final int? borrowerId;

  @override
  ConsumerState<LoanApplicationPage> createState() =>
      _LoanApplicationPageState();
}

class _LoanApplicationPageState extends ConsumerState<LoanApplicationPage> {
  static const _termOptions = [6, 12, 18, 24];

  final _formKey = GlobalKey<FormState>();
  final _borrowerId = TextEditingController();
  final _amount = TextEditingController();

  int? _productId;
  int? _term;
  DateTime? _disbursementDate;

  bool _saving = false;
  bool _dirty = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.borrowerId != null) {
      _borrowerId.text = '${widget.borrowerId}';
    }
    for (final c in [_borrowerId, _amount]) {
      c.addListener(() => _dirty = true);
    }
  }

  @override
  void dispose() {
    for (final c in [_borrowerId, _amount]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(LoanProduct? product) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (product == null) return;
    final confirm = await AppConfirmationDialog.show(
      context,
      title: 'Submit application',
      message: 'Create this loan application?',
      confirmLabel: 'Submit',
    );
    if (!confirm || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final loan = await ref.read(loanRepositoryProvider).apply({
        'borrower_id': int.parse(_borrowerId.text.trim()),
        'loan_product_id': product.id,
        'principal': double.parse(_amount.text.replaceAll(',', '')),
        'term_months': _term,
        if (_disbursementDate != null)
          'disbursement_date':
              DateFormat('yyyy-MM-dd').format(_disbursementDate!),
      });
      _dirty = false;
      ref.invalidate(loanListProvider);
      ref.invalidate(loanDetailProvider(loan.id));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Loan application submitted')),
        );
        context.go(Routes.loanDetail(loan.id));
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(loanProductsProvider);
    final productItems = products.value?.items ?? const <LoanProduct>[];
    // Resolve the selection against the currently loaded list so the
    // dropdown value is always one of its items.
    final product = _productId == null
        ? null
        : productItems.where((p) => p.id == _productId).firstOrNull;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !_dirty) return;
        final discard = await UnsavedChangesGuard.confirmDiscard(context);
        if (discard && context.mounted) context.pop();
      },
      child: AppPageScaffold(
        title: 'Loan application',
        maxWidth: AppDimensions.formMaxWidth,
        child: Form(
          key: _formKey,
          onChanged: () => _dirty = true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (products.hasError) ...[
                Text(
                  'Could not load loan products.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                TextButton(
                  onPressed: () => ref.invalidate(loanProductsProvider),
                  child: const Text('Retry'),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              AppTextField(
                label: 'Borrower ID',
                required: true,
                controller: _borrowerId,
                hint: 'Borrower ID \u2014 from Borrowers page',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (v) {
                  final requiredError = Validators.required(v, 'Borrower ID');
                  if (requiredError != null) return requiredError;
                  return int.tryParse(v!.trim()) == null
                      ? 'Enter a valid borrower ID'
                      : null;
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              AppDropdown<LoanProduct>(
                label: 'Product',
                required: true,
                value: product,
                hint: products.isLoading
                    ? 'Loading products\u2026'
                    : 'Select product',
                items: [
                  for (final p in productItems)
                    DropdownMenuItem(
                      value: p,
                      child: Text(
                        '${p.name} \u00b7 ${Formatters.percent(p.interestRate / 100)}',
                      ),
                    ),
                ],
                onChanged: (p) {
                  setState(() {
                    _productId = p?.id;
                    _dirty = true;
                    if (p != null && _termOptions.contains(p.termMonths)) {
                      _term = p.termMonths;
                    }
                  });
                  // Re-validate the amount against the new product bounds.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _formKey.currentState?.validate();
                  });
                },
                validator: (v) => v == null ? 'Product is required' : null,
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Loan amount',
                required: true,
                controller: _amount,
                hint: product == null
                    ? 'Amount'
                    : '${Formatters.peso(product.minAmount, showCents: false)} \u2013 ${Formatters.peso(product.maxAmount, showCents: false)}',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                prefixIcon: Icons.payments_outlined,
                validator: (v) => Validators.amount(
                  v,
                  min: product?.minAmount,
                  max: product?.maxAmount,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppDropdown<int>(
                label: 'Term (months)',
                required: true,
                value: _term,
                hint: 'Select term',
                items: const [
                  DropdownMenuItem(value: 6, child: Text('6 months')),
                  DropdownMenuItem(value: 12, child: Text('12 months')),
                  DropdownMenuItem(value: 18, child: Text('18 months')),
                  DropdownMenuItem(value: 24, child: Text('24 months')),
                ],
                onChanged: (v) => setState(() {
                  _term = v;
                  _dirty = true;
                }),
                validator: (v) => v == null ? 'Term is required' : null,
              ),
              const SizedBox(height: AppSpacing.lg),
              AppDatePicker(
                label: 'Disbursement date',
                value: _disbursementDate,
                onChanged: (d) => setState(() {
                  _disbursementDate = d;
                  _dirty = true;
                }),
              ),
              const SizedBox(height: AppSpacing.xxl),
              AppPrimaryButton(
                label: 'Submit application',
                icon: Icons.add_card_outlined,
                loading: _saving,
                expand: true,
                onPressed: _saving ? null : () => _save(product),
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }
}
