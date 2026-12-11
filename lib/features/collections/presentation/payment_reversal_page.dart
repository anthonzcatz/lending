import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/utils/validators.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_dialogs.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/collections/application/collection_providers.dart';
import 'package:lending_app/features/collections/data/collection_repository.dart';
import 'package:lending_app/shared/models/payment.dart';

/// PaymentReversalPage — reverse a posted payment with a mandatory
/// reason and danger confirmation. Reversed payments show a notice
/// instead of the form.
class PaymentReversalPage extends ConsumerStatefulWidget {
  const PaymentReversalPage({super.key, required this.paymentId});

  final int paymentId;

  @override
  ConsumerState<PaymentReversalPage> createState() =>
      _PaymentReversalPageState();
}

class _PaymentReversalPageState
    extends ConsumerState<PaymentReversalPage> {
  final _formKey = GlobalKey<FormState>();
  final _reason = TextEditingController();

  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _reverse(Payment payment) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Reverse payment?',
      message:
          'This will reverse ${payment.receiptNo.isEmpty ? 'receipt #${payment.id}' : payment.receiptNo} '
          'for ${Formatters.peso(payment.amount)} and restore the '
          'borrower\'s outstanding balance.',
      confirmLabel: 'Reverse payment',
      danger: true,
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(collectionRepositoryProvider).reverse(
            payment.id,
            reason: _reason.text.trim(),
          );
      ref
        ..invalidate(paymentHistoryProvider)
        ..invalidate(paymentDetailProvider(payment.id))
        ..invalidate(collectionDueProvider)
        ..invalidate(collectionDashboardProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Payment reversed')),
        );
        context.pop();
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(paymentDetailProvider(widget.paymentId));
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Reverse payment',
      maxWidth: AppDimensions.formMaxWidth,
      child: detail.when(
        loading: () => const AppLoadingState(height: 400),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 400,
          onRetry: () =>
              ref.invalidate(paymentDetailProvider(widget.paymentId)),
        ),
        data: (payment) {
          if (payment.isReversed) {
            return const AppEmptyState(
              title: 'Already reversed',
              message:
                  'This payment has already been reversed and can no '
                  'longer be modified.',
              icon: Icons.undo_outlined,
              height: 400,
            );
          }
          return Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Payment summary ─────────────────────────────────
                Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      _row(
                        context,
                        'Receipt',
                        payment.receiptNo.isEmpty
                            ? '#${payment.id}'
                            : payment.receiptNo,
                      ),
                      _row(
                        context,
                        'Borrower',
                        payment.borrowerName.isEmpty
                            ? '\u2014'
                            : payment.borrowerName,
                      ),
                      _row(
                        context,
                        'Loan no.',
                        payment.loanNo.isEmpty
                            ? '#${payment.loanId}'
                            : payment.loanNo,
                      ),
                      _row(
                        context,
                        'Amount',
                        Formatters.peso(payment.amount),
                        emphasize: true,
                      ),
                      _row(
                        context,
                        'Method',
                        Formatters.titleCase(payment.method),
                      ),
                      _row(
                        context,
                        'Date',
                        Formatters.dateTime(payment.paidAt),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: TextStyle(color: scheme.error),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                AppTextField(
                  label: 'Reason for reversal',
                  required: true,
                  controller: _reason,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) =>
                      Validators.required(v, 'Reason for reversal'),
                ),
                const SizedBox(height: AppSpacing.xxl),
                AppPrimaryButton(
                  label: 'Reverse payment',
                  icon: Icons.undo_outlined,
                  danger: true,
                  loading: _submitting,
                  expand: true,
                  onPressed:
                      _submitting ? null : () => _reverse(payment),
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          );
        },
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
            width: 120,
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
