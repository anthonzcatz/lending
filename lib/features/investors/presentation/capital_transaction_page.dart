import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/theme/app_colors.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/utils/validators.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_dialogs.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/features/investors/application/investor_providers.dart';
import 'package:lending_app/features/investors/data/investor_repository.dart';

/// CapitalTransactionPage — validated form for recording a capital
/// contribution or withdrawal against an investor. Requires a
/// confirmation dialog before posting (financial-record rule).
class CapitalTransactionPage extends ConsumerStatefulWidget {
  const CapitalTransactionPage({
    super.key,
    required this.investorId,
    required this.isContribution,
  });

  final int investorId;
  final bool isContribution;

  @override
  ConsumerState<CapitalTransactionPage> createState() =>
      _CapitalTransactionPageState();
}

class _CapitalTransactionPageState
    extends ConsumerState<CapitalTransactionPage> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _notes = TextEditingController();

  DateTime _date = DateTime.now();
  bool _saving = false;
  bool _dirty = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => _dirty = true);
    _notes.addListener(() => _dirty = true);
  }

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  String get _type =>
      widget.isContribution ? 'contribution' : 'withdrawal';

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = double.parse(_amount.text.replaceAll(',', ''));

    final confirmed = await AppConfirmationDialog.show(
      context,
      title: widget.isContribution
          ? 'Record contribution?'
          : 'Record withdrawal?',
      message: widget.isContribution
          ? 'Add ${Formatters.peso(amount)} to this investor\'s capital.'
          : 'Deduct ${Formatters.peso(amount)} from this investor\'s capital. This reduces their available capital.',
      confirmLabel: widget.isContribution ? 'Contribute' : 'Withdraw',
      danger: !widget.isContribution,
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(investorRepositoryProvider).transact(
            widget.investorId,
            type: _type,
            amount: amount,
            notes: _notes.text.trim().isEmpty
                ? null
                : _notes.text.trim(),
          );
      _dirty = false;
      ref.invalidate(investorListProvider);
      ref.invalidate(investorDetailProvider(widget.investorId));
      ref.invalidate(capitalHistoryProvider(widget.investorId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.isContribution
                  ? 'Contribution recorded'
                  : 'Withdrawal recorded',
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
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !_dirty) return;
        final discard = await UnsavedChangesGuard.confirmDiscard(context);
        if (discard && context.mounted) context.pop();
      },
      child: AppPageScaffold(
        title: widget.isContribution
            ? 'Capital contribution'
            : 'Capital withdrawal',
        maxWidth: AppDimensions.formMaxWidth,
        child: Form(
          key: _formKey,
          onChanged: () => _dirty = true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!widget.isContribution) ...[
                Builder(
                  builder: (context) {
                    final warning = AppColors.warningAccentFor(
                      Theme.of(context).colorScheme.brightness,
                    );
                    return Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: warning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: warning.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.warning_amber_outlined,
                              size: 18, color: warning),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'A withdrawal reduces the investor\'s available capital.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: warning),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              if (_error != null) ...[
                Text(
                  _error!,
                  style: TextStyle(color: scheme.error),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              AppTextField(
                label: 'Amount',
                required: true,
                controller: _amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                prefixIcon: Icons.payments_outlined,
                validator: (v) => Validators.amount(v, min: 1),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppDatePicker(
                label: 'Date',
                required: true,
                value: _date,
                lastDate: DateTime.now(),
                onChanged: (d) => setState(() => _date = d),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Notes',
                controller: _notes,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: AppSpacing.xxl),
              AppPrimaryButton(
                label: widget.isContribution
                    ? 'Record contribution'
                    : 'Record withdrawal',
                icon: widget.isContribution
                    ? Icons.add_circle_outline
                    : Icons.remove_circle_outline,
                loading: _saving,
                expand: true,
                danger: !widget.isContribution,
                onPressed: _saving ? null : _save,
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }
}
