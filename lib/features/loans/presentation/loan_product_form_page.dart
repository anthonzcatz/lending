import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/validators.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_dialogs.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/features/loans/data/loan_repository.dart';

/// Create/edit a reusable loan product. Existing loans keep the rate,
/// term, and interest type they were created with; edits only apply to
/// new applications.
class LoanProductFormPage extends ConsumerStatefulWidget {
  const LoanProductFormPage({super.key, this.productId});

  final int? productId;

  @override
  ConsumerState<LoanProductFormPage> createState() =>
      _LoanProductFormPageState();
}

class _LoanProductFormPageState extends ConsumerState<LoanProductFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _interestRate = TextEditingController();
  final _termMonths = TextEditingController();
  final _minAmount = TextEditingController();
  final _maxAmount = TextEditingController();
  final _penaltyRate = TextEditingController();

  String _interestType = 'flat';
  bool _isActive = true;
  bool _loading = false;
  bool _saving = false;
  bool _dirty = false;
  String? _error;

  bool get _isEdit => widget.productId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) _load();
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _description,
      _interestRate,
      _termMonths,
      _minAmount,
      _maxAmount,
      _penaltyRate,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final product = await ref
          .read(loanRepositoryProvider)
          .productDetail(widget.productId!);
      _name.text = product.name;
      _description.text = product.description ?? '';
      _interestRate.text = _plainNumber(product.interestRate);
      _termMonths.text = product.termMonths.toString();
      _minAmount.text = _plainNumber(product.minAmount);
      _maxAmount.text = _plainNumber(product.maxAmount);
      _penaltyRate.text = _plainNumber(product.penaltyRate);
      _interestType = product.interestType;
      _isActive = product.isActive;
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _plainNumber(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();

  double? _number(TextEditingController controller) =>
      double.tryParse(controller.text.replaceAll(',', '').trim());

  String? _amountValidator(String? value, {required bool optionalZero}) {
    final base = Validators.amount(value, min: 0);
    if (base != null) return base;
    final parsed = double.tryParse(value!.replaceAll(',', ''));
    if (!optionalZero && (parsed == null || parsed <= 0)) {
      return 'Enter an amount greater than zero';
    }
    return null;
  }

  String? _termValidator(String? value) {
    if (value == null || value.trim().isEmpty) return 'Term is required';
    final parsed = int.tryParse(value.trim());
    if (parsed == null || parsed < 1 || parsed > 120) {
      return 'Enter a term from 1 to 120 months';
    }
    return null;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final minAmount = _number(_minAmount) ?? 0;
    final maxAmount = _number(_maxAmount) ?? 0;
    if (maxAmount > 0 && maxAmount < minAmount) {
      setState(() {
        _error =
            'Maximum amount must be zero (unlimited) or greater than the minimum amount.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'description': _description.text.trim(),
      'interest_rate': _number(_interestRate) ?? 0,
      'interest_type': _interestType,
      'term_months': int.parse(_termMonths.text.trim()),
      'min_amount': minAmount,
      'max_amount': maxAmount,
      'penalty_rate': _number(_penaltyRate) ?? 0,
      'is_active': _isActive,
    };

    try {
      final repository = ref.read(loanRepositoryProvider);
      final product = _isEdit
          ? await repository.updateProduct(widget.productId!, body)
          : await repository.createProduct(body);
      _dirty = false;
      ref.invalidate(loanProductsProvider);
      ref.invalidate(loanProductDetailProvider(product.id));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEdit ? 'Loan product updated' : 'Loan product created',
            ),
          ),
        );
        context.pop();
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !_dirty) return;
        final discard = await UnsavedChangesGuard.confirmDiscard(context);
        if (discard && context.mounted) context.pop();
      },
      child: AppPageScaffold(
        title: _isEdit ? 'Edit loan product' : 'New loan product',
        maxWidth: AppDimensions.formMaxWidth,
        child: Form(
          key: _formKey,
          onChanged: () => _dirty = true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_loading) const LinearProgressIndicator(minHeight: 2),
              if (_error != null) ...[
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                const SizedBox(height: AppSpacing.md),
              ],
              AppTextField(
                label: 'Product name',
                required: true,
                controller: _name,
                hint: 'Salary loan, emergency loan, business loan',
                textCapitalization: TextCapitalization.words,
                validator: (value) =>
                    Validators.required(value, 'Product name'),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Description',
                controller: _description,
                hint: 'Who this product is for and any important conditions',
                maxLines: 3,
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Interest rate (% per year)',
                      required: true,
                      controller: _interestRate,
                      hint: '12',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: Validators.rate,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: AppDropdown<String>(
                      label: 'Interest type',
                      required: true,
                      value: _interestType,
                      items: const [
                        DropdownMenuItem(value: 'flat', child: Text('Flat')),
                        DropdownMenuItem(
                          value: 'diminishing',
                          child: Text('Diminishing'),
                        ),
                      ],
                      onChanged: (value) {
                        _dirty = true;
                        setState(() => _interestType = value ?? 'flat');
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Default term (months)',
                required: true,
                controller: _termMonths,
                hint: '6',
                keyboardType: TextInputType.number,
                validator: _termValidator,
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Minimum amount',
                      required: true,
                      controller: _minAmount,
                      hint: '1,000',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (value) =>
                          _amountValidator(value, optionalZero: false),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: AppTextField(
                      label: 'Maximum amount',
                      required: true,
                      controller: _maxAmount,
                      hint: '0 = unlimited',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (value) =>
                          _amountValidator(value, optionalZero: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Penalty rate (% per day)',
                required: true,
                controller: _penaltyRate,
                hint: '0.10',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: Validators.rate,
              ),
              const SizedBox(height: AppSpacing.lg),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Available for new applications'),
                subtitle: const Text(
                  'Inactive products stay on existing loans but cannot be selected for new applications.',
                ),
                value: _isActive,
                onChanged: (value) {
                  _dirty = true;
                  setState(() => _isActive = value);
                },
              ),
              const SizedBox(height: AppSpacing.xxl),
              AppPrimaryButton(
                label: _isEdit ? 'Save product' : 'Create product',
                icon: Icons.inventory_2_outlined,
                loading: _saving,
                expand: true,
                onPressed: _saving || _loading ? null : _save,
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }
}
