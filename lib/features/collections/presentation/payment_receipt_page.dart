import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/collections/application/collection_providers.dart';
import 'package:lending_app/shared/models/payment.dart';

/// PaymentReceiptPage — printable-style receipt after a payment is
/// posted: receipt number, parties, amount received, allocation split,
/// collector and status.
class PaymentReceiptPage extends ConsumerWidget {
  const PaymentReceiptPage({super.key, required this.paymentId});

  final int paymentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(paymentDetailProvider(paymentId));
    return AppPageScaffold(
      title: 'Payment receipt',
      maxWidth: AppDimensions.formMaxWidth,
      onRefresh: () async =>
          ref.invalidate(paymentDetailProvider(paymentId)),
      child: detail.when(
        loading: () => const AppLoadingState(height: 400),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 400,
          onRetry: () =>
              ref.invalidate(paymentDetailProvider(paymentId)),
        ),
        data: (payment) => _Body(payment: payment),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Receipt header ────────────────────────────────────
              Text(
                'OFFICIAL RECEIPT',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                payment.receiptNo.isEmpty
                    ? 'Receipt #${payment.id}'
                    : payment.receiptNo,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Center(child: AppStatusBadge(status: payment.status)),
              const SizedBox(height: AppSpacing.lg),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.lg),

              // ── Amount received ───────────────────────────────────
              Text(
                'Amount received',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: AppSpacing.xxs),
              Center(
                child: AppAmountDisplay(amount: payment.amount, size: 32),
              ),
              const SizedBox(height: AppSpacing.lg),
              const Divider(height: 1),

              // ── Details ───────────────────────────────────────────
              _row(context, 'Date', Formatters.dateTime(payment.paidAt)),
              _row(context, 'Borrower',
                  payment.borrowerName.isEmpty ? '\u2014' : payment.borrowerName),
              _row(context, 'Loan no.',
                  payment.loanNo.isEmpty ? '#${payment.loanId}' : payment.loanNo),
              _row(context, 'Method', Formatters.titleCase(payment.method)),
              _row(
                context,
                'Collected by',
                payment.collectedBy.isEmpty ? '\u2014' : payment.collectedBy,
              ),
              if (payment.notes != null && payment.notes!.isNotEmpty)
                _row(context, 'Notes', payment.notes!),
              const Divider(height: AppSpacing.xl),

              // ── Allocation ────────────────────────────────────────
              Text('Applied to', style: theme.textTheme.labelMedium),
              const SizedBox(height: AppSpacing.xs),
              _row(context, 'Principal',
                  Formatters.peso(payment.principalPaid)),
              _row(context, 'Interest',
                  Formatters.peso(payment.interestPaid)),
              _row(context, 'Penalty',
                  Formatters.peso(payment.penaltyPaid)),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Actions ─────────────────────────────────────────────────
        if (!payment.isReversed) ...[
          AppSecondaryButton(
            label: 'Reverse payment',
            icon: Icons.undo_outlined,
            expand: true,
            onPressed: () =>
                context.push(Routes.paymentReversal(payment.id)),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        AppPrimaryButton(
          label: 'Done',
          icon: Icons.check,
          expand: true,
          onPressed: () => context.go(Routes.collections),
        ),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }

  Widget _row(BuildContext context, String label, String value) {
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
            child: Text(value, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
