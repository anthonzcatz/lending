import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/theme/app_colors.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/collections/data/collection_repository.dart';
import 'package:lending_app/shared/models/payment.dart';

/// PaymentAllocationPage — standalone server-side allocation preview:
/// how a payment of [amount] to [loanId] would split across penalty,
/// interest and principal before it is posted.
class PaymentAllocationPage extends ConsumerStatefulWidget {
  const PaymentAllocationPage({
    super.key,
    required this.loanId,
    required this.amount,
  });

  final int loanId;
  final double amount;

  @override
  ConsumerState<PaymentAllocationPage> createState() =>
      _PaymentAllocationPageState();
}

class _PaymentAllocationPageState
    extends ConsumerState<PaymentAllocationPage> {
  late Future<PaymentAllocationPreview> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<PaymentAllocationPreview> _load() {
    return ref.read(collectionRepositoryProvider).previewAllocation(
          loanId: widget.loanId,
          amount: widget.amount,
        );
  }

  void _retry() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: 'Payment allocation',
      maxWidth: AppDimensions.formMaxWidth,
      child: FutureBuilder<PaymentAllocationPreview>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return AppErrorState(
              message: snapshot.error.toString(),
              height: 400,
              onRetry: _retry,
            );
          }
          final preview = snapshot.data;
          if (preview == null) {
            return const AppLoadingState(height: 400);
          }
          return _Body(preview: preview);
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.preview});

  final PaymentAllocationPreview preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final allocated =
        preview.penalty + preview.interest + preview.principal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Amount being allocated ──────────────────────────────────
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              Text('Payment amount', style: theme.textTheme.labelMedium),
              const SizedBox(height: AppSpacing.xs),
              AppAmountDisplay(amount: preview.amount, size: 30),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ── Split bar ───────────────────────────────────────────────
        if (allocated > 0)
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  _Segment(
                    flex: (preview.penalty / allocated * 1000).round(),
                    color: AppColors.dangerAccentFor(scheme.brightness),
                  ),
                  _Segment(
                    flex: (preview.interest / allocated * 1000).round(),
                    color: AppColors.warningAccentFor(scheme.brightness),
                  ),
                  _Segment(
                    flex: (preview.principal / allocated * 1000).round(),
                    color: AppColors.primaryAccentFor(scheme.brightness),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.lg),

        // ── Breakdown rows ──────────────────────────────────────────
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
                'Penalty',
                preview.penalty,
                dot: AppColors.dangerAccentFor(scheme.brightness),
              ),
              _row(
                context,
                'Interest',
                preview.interest,
                dot: AppColors.warningAccentFor(scheme.brightness),
              ),
              _row(
                context,
                'Principal',
                preview.principal,
                dot: AppColors.primaryAccentFor(scheme.brightness),
              ),
              const Divider(height: AppSpacing.xl),
              _row(context, 'Excess', preview.excess),
              _row(
                context,
                'Remaining balance after posting',
                preview.remainingBalance,
                emphasize: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    double value, {
    Color? dot,
    bool emphasize = false,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          if (dot != null) ...[
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: dot,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(
            child: Text(label, style: theme.textTheme.labelMedium),
          ),
          Text(
            Formatters.peso(value),
            style: emphasize
                ? theme.textTheme.titleMedium
                : theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.flex, required this.color});

  final int flex;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (flex <= 0) return const SizedBox.shrink();
    return Expanded(flex: flex, child: ColoredBox(color: color));
  }
}
