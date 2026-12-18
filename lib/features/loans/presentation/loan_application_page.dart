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
import 'package:lending_app/features/borrowers/data/borrower_repository.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/features/loans/application/repayment_schedule_rules.dart';
import 'package:lending_app/features/loans/data/loan_repository.dart';
import 'package:lending_app/shared/models/borrower.dart';
import 'package:lending_app/shared/models/loan.dart';

/// LoanApplicationPage — validated form for a new loan application.
/// Confirmation dialog before posting, duplicate-submit prevention
/// and unsaved-change guard per spec.
class LoanApplicationPage extends ConsumerStatefulWidget {
  const LoanApplicationPage({super.key, this.borrowerId, this.productId});

  /// Optional borrower preselect (e.g. from the borrower detail page).
  final int? borrowerId;
  final int? productId;

  @override
  ConsumerState<LoanApplicationPage> createState() =>
      _LoanApplicationPageState();
}

class _LoanApplicationPageState extends ConsumerState<LoanApplicationPage> {
  static const _termOptions = [6, 12, 18, 24];

  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _comakerName = TextEditingController();
  final _comakerPhone = TextEditingController();
  final _comakerRelation = TextEditingController();
  final _collateralDescription = TextEditingController();
  final _collateralValue = TextEditingController();

  Borrower? _borrower;
  int? _productId;
  String? _collateralType;
  int? _term;
  DateTime? _plannedDisbursementDate;
  DateTime? _firstPaymentDate;
  int? _monthlyPaymentDay;
  String _repaymentFrequency = 'monthly';
  bool _monthlyPaymentDayCustomized = false;

  bool _saving = false;
  bool _dirty = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final today = RepaymentScheduleRules.dateOnly(DateTime.now());
    _monthlyPaymentDay = today.day;
    _firstPaymentDate = RepaymentScheduleRules.firstPaymentDate(
      frequency: 'monthly',
      releaseDate: today,
      monthlyDay: today.day,
    );
    _productId = widget.productId;
    _amount.addListener(() => _dirty = true);
    if (widget.borrowerId != null) _loadPreselectedBorrower();
  }

  void _refreshFirstPaymentDate({
    bool resetMonthlyDay = false,
    bool preserveCadence = false,
  }) {
    final releaseDate = RepaymentScheduleRules.dateOnly(
      _plannedDisbursementDate ?? DateTime.now(),
    );
    final previousFirstPayment = _firstPaymentDate;
    if (_repaymentFrequency == 'monthly') {
      if (resetMonthlyDay && !_monthlyPaymentDayCustomized) {
        _monthlyPaymentDay = releaseDate.day;
      }
    }

    if (preserveCadence && previousFirstPayment != null) {
      final termEnd = _term == null
          ? DateTime(2100)
          : RepaymentScheduleRules.termEndDate(releaseDate, _term!);
      if (previousFirstPayment.isAfter(releaseDate) &&
          !previousFirstPayment.isAfter(termEnd)) {
        _firstPaymentDate = previousFirstPayment;
        return;
      }

      _firstPaymentDate = RepaymentScheduleRules.nextDateAfterRelease(
        frequency: _repaymentFrequency,
        releaseDate: releaseDate,
        monthlyDay: _monthlyPaymentDay,
        anchorDate: previousFirstPayment.isAfter(termEnd)
            ? null
            : previousFirstPayment,
      );
      return;
    }

    _firstPaymentDate = RepaymentScheduleRules.firstPaymentDate(
      frequency: _repaymentFrequency,
      releaseDate: releaseDate,
      monthlyDay: _monthlyPaymentDay,
    );
  }

  Future<void> _loadPreselectedBorrower() async {
    try {
      final borrower = await ref
          .read(borrowerRepositoryProvider)
          .detail(widget.borrowerId!);
      if (mounted) setState(() => _borrower = borrower);
    } on ApiException {
      // Leave unselected — the user can still pick a borrower.
    }
  }

  Future<List<Borrower>> _searchBorrowers(String query) async {
    final page = await ref
        .read(borrowerRepositoryProvider)
        .list(
          ListQuery(
            search: query,
            filters: const {'status': 'active'},
            sortBy: 'name',
            sortDir: 'asc',
          ),
        );
    return page.items;
  }

  @override
  void dispose() {
    _amount.dispose();
    _comakerName.dispose();
    _comakerPhone.dispose();
    _comakerRelation.dispose();
    _collateralDescription.dispose();
    _collateralValue.dispose();
    super.dispose();
  }

  Future<void> _save(LoanProduct? product) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (product == null) return;
    final releaseAnchor = RepaymentScheduleRules.dateOnly(
      _plannedDisbursementDate ?? DateTime.now(),
    );
    final firstPaymentDate =
        _firstPaymentDate ??
        RepaymentScheduleRules.firstPaymentDate(
          frequency: _repaymentFrequency,
          releaseDate: releaseAnchor,
          monthlyDay: _monthlyPaymentDay,
        );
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
        'borrower_id': _borrower!.id,
        'loan_product_id': product.id,
        'principal': double.parse(_amount.text.replaceAll(',', '')),
        'term_months': _term,
        if (_plannedDisbursementDate != null)
          'planned_disbursement_date': DateFormat(
            'yyyy-MM-dd',
          ).format(_plannedDisbursementDate!),
        'repayment_frequency': _repaymentFrequency,
        'first_payment_date': DateFormat('yyyy-MM-dd').format(firstPaymentDate),
        if (_repaymentFrequency == 'monthly')
          'repayment_day_of_month': _monthlyPaymentDay,
        if (_comakerName.text.trim().isNotEmpty)
          'comaker_name': _comakerName.text.trim(),
        if (_comakerPhone.text.trim().isNotEmpty)
          'comaker_phone': _comakerPhone.text.trim(),
        if (_comakerRelation.text.trim().isNotEmpty)
          'comaker_relation': _comakerRelation.text.trim(),
        if (_collateralType != null) 'collateral_type': _collateralType,
        if (_collateralDescription.text.trim().isNotEmpty)
          'collateral_description': _collateralDescription.text.trim(),
        if (double.tryParse(_collateralValue.text.trim()) != null)
          'collateral_value': double.parse(_collateralValue.text.trim()),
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
    final productItems = (products.value?.items ?? const <LoanProduct>[])
        .where((product) => product.isActive)
        .toList();
    // Resolve the selection against the currently loaded list so the
    // dropdown value is always one of its items.
    final product = _productId == null
        ? null
        : productItems.where((p) => p.id == _productId).firstOrNull;
    final termOptions = {
      ..._termOptions,
      if (product != null) product.termMonths,
      ?_term,
    }.toList()..sort();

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
              AppEntityPicker<Borrower>(
                label: 'Borrower',
                required: true,
                value: _borrower,
                hint: 'Select borrower',
                searchHint: 'Search name, reference no., phone',
                emptyLabel: 'No active borrowers found',
                loader: _searchBorrowers,
                itemTitle: (b) => b.fullName,
                itemSubtitle: (b) => b.referenceNo,
                itemTrailing: (b) => b.activeLoans > 0
                    ? Text(
                        '${b.activeLoans} active',
                        style: Theme.of(context).textTheme.labelSmall,
                      )
                    : null,
                onChanged: (b) => setState(() {
                  _borrower = b;
                  _dirty = true;
                }),
                validator: (v) => v == null ? 'Borrower is required' : null,
              ),
              if (_borrower != null && _borrower!.riskLevel != 'normal') ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.errorContainer.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          _borrower!.riskLevel == 'blacklisted'
                              ? 'This borrower is blacklisted — the application will be rejected unless their risk level is cleared first.'
                              : 'This borrower is on the watchlist. Review their history before proceeding.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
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
                    if (p != null) {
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
                    : product.maxAmount > 0
                    ? '${Formatters.peso(product.minAmount, showCents: false)} – ${Formatters.peso(product.maxAmount, showCents: false)}'
                    : 'From ${Formatters.peso(product.minAmount, showCents: false)}',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                prefixIcon: Icons.payments_outlined,
                validator: (v) => Validators.amount(
                  v,
                  min: product?.minAmount,
                  max: product != null && product.maxAmount > 0
                      ? product.maxAmount
                      : null,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppDropdown<int>(
                label: 'Loan term (months)',
                required: true,
                value: _term,
                hint: 'Select term',
                items: [
                  for (final months in termOptions)
                    DropdownMenuItem(
                      value: months,
                      child: Text('$months months'),
                    ),
                ],
                onChanged: (v) => setState(() {
                  _term = v;
                  if (v != null &&
                      _firstPaymentDate != null &&
                      _firstPaymentDate!.isAfter(
                        RepaymentScheduleRules.termEndDate(
                          _plannedDisbursementDate ?? DateTime.now(),
                          v,
                        ),
                      )) {
                    _refreshFirstPaymentDate(preserveCadence: true);
                  }
                  _dirty = true;
                }),
                validator: (v) => v == null ? 'Term is required' : null,
              ),
              const SizedBox(height: AppSpacing.lg),
              AppDatePicker(
                label: 'Planned release date',
                value: _plannedDisbursementDate,
                onChanged: (d) => setState(() {
                  _plannedDisbursementDate = RepaymentScheduleRules.dateOnly(d);
                  _refreshFirstPaymentDate(
                    resetMonthlyDay: true,
                    preserveCadence: true,
                  );
                  _dirty = true;
                }),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'The actual release date is confirmed when the loan is approved and funds are released.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.lg),
              AppDropdown<String>(
                label: 'Repayment frequency',
                required: true,
                value: _repaymentFrequency,
                items: const [
                  DropdownMenuItem(
                    value: 'weekly',
                    child: Text('Weekly (every 7 days)'),
                  ),
                  DropdownMenuItem(
                    value: 'every_15_days',
                    child: Text('Every 15 days'),
                  ),
                  DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                ],
                onChanged: (frequency) {
                  if (frequency == null) return;
                  setState(() {
                    _repaymentFrequency = frequency;
                    _refreshFirstPaymentDate(resetMonthlyDay: true);
                    _dirty = true;
                  });
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              if (_repaymentFrequency == 'monthly') ...[
                AppDropdown<int>(
                  label: 'Monthly payment day',
                  required: true,
                  value: _monthlyPaymentDay,
                  items: [
                    for (var day = 1; day <= 31; day++)
                      DropdownMenuItem(
                        value: day,
                        child: Text(
                          day == 31
                              ? 'Day 31 (last day in shorter months)'
                              : 'Day $day',
                        ),
                      ),
                  ],
                  onChanged: (day) {
                    if (day == null) return;
                    setState(() {
                      _monthlyPaymentDay = day;
                      _monthlyPaymentDayCustomized = true;
                      _refreshFirstPaymentDate();
                      _dirty = true;
                    });
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                AppDatePicker(
                  label: 'First payment date',
                  value: _firstPaymentDate,
                  required: true,
                  firstDate: RepaymentScheduleRules.dateOnly(
                    (_plannedDisbursementDate ?? DateTime.now()).add(
                      const Duration(days: 1),
                    ),
                  ),
                  lastDate: _term == null
                      ? DateTime(2100)
                      : RepaymentScheduleRules.termEndDate(
                          _plannedDisbursementDate ?? DateTime.now(),
                          _term!,
                        ),
                  onChanged: (date) => setState(() {
                    _firstPaymentDate = RepaymentScheduleRules.dateOnly(date);
                    if (!_monthlyPaymentDayCustomized) {
                      _monthlyPaymentDay = date.day;
                      _monthlyPaymentDayCustomized = true;
                    }
                    _dirty = true;
                  }),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Monthly payments recur on day '
                  '${_monthlyPaymentDay ?? '—'}. Short months use their last day, '
                  'then return to the selected day.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ] else ...[
                AppDatePicker(
                  label: 'First payment date',
                  value: _firstPaymentDate,
                  required: true,
                  firstDate: RepaymentScheduleRules.dateOnly(
                    (_plannedDisbursementDate ?? DateTime.now()).add(
                      const Duration(days: 1),
                    ),
                  ),
                  lastDate: _term == null
                      ? DateTime(2100)
                      : RepaymentScheduleRules.termEndDate(
                          _plannedDisbursementDate ?? DateTime.now(),
                          _term!,
                        ),
                  onChanged: (date) => setState(() {
                    _firstPaymentDate = RepaymentScheduleRules.dateOnly(date);
                    _dirty = true;
                  }),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _repaymentFrequency == 'weekly'
                      ? 'Following payments repeat every 7 days on the same weekday.'
                      : 'Following payments repeat every 15 calendar days from this date.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: AppSpacing.xxl),
              Text(
                'Co-maker (optional)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Co-maker name',
                controller: _comakerName,
                hint: 'Full name',
                prefixIcon: Icons.person_outline,
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Phone',
                      controller: _comakerPhone,
                      hint: '09xx xxx xxxx',
                      keyboardType: TextInputType.phone,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: AppTextField(
                      label: 'Relation',
                      controller: _comakerRelation,
                      hint: 'e.g. Spouse',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xxl),
              Text(
                'Collateral (optional)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.md),
              AppDropdown<String>(
                label: 'Collateral type',
                value: _collateralType,
                hint: 'Select type',
                items: const [
                  DropdownMenuItem(
                    value: 'real_estate',
                    child: Text('Real estate'),
                  ),
                  DropdownMenuItem(value: 'vehicle', child: Text('Vehicle')),
                  DropdownMenuItem(
                    value: 'appliance',
                    child: Text('Appliance/gadget'),
                  ),
                  DropdownMenuItem(value: 'jewelry', child: Text('Jewelry')),
                  DropdownMenuItem(value: 'atm_card', child: Text('ATM card')),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged: (v) => setState(() {
                  _collateralType = v;
                  _dirty = true;
                }),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Description',
                controller: _collateralDescription,
                hint: 'e.g. 2022 Honda Click, plate 1234XY',
                maxLines: 2,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Estimated value',
                controller: _collateralValue,
                hint: '0.00',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                prefixIcon: Icons.payments_outlined,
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
