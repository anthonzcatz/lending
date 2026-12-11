import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_dialogs.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/features/loans/data/loan_repository.dart';
import 'package:lending_app/shared/models/loan.dart';

/// LoanApprovalPage — loan summary plus approve / reject actions.
/// Every posting is preceded by a confirmation dialog; reject asks
/// for a reason. Buttons require the `loans.approve` permission.
class LoanApprovalPage extends ConsumerStatefulWidget {
  const LoanApprovalPage({super.key, required this.loanId});

  final int loanId;

  @override
  ConsumerState<LoanApprovalPage> createState() => _LoanApprovalPageState();
}

class _LoanApprovalPageState extends ConsumerState<LoanApprovalPage> {
  bool _approving = false;
  bool _rejecting = false;
  String? _error;

  bool get _canApprove =>
      ref.read(authControllerProvider).user?.can('loans.approve') ?? true;

  Future<void> _approve(Loan loan) async {
    final confirm = await AppConfirmationDialog.show(
      context,
      title: 'Approve loan',
      message: 'Approve ${loan.loanNo} for '
          '${Formatters.peso(loan.principal)}?',
      confirmLabel: 'Approve',
    );
    if (!confirm || !mounted) return;
    setState(() {
      _approving = true;
      _error = null;
    });
    try {
      await ref.read(loanRepositoryProvider).approve(widget.loanId);
      ref.invalidate(loanDetailProvider(widget.loanId));
      ref.invalidate(loanListProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loan approved')),
      );
      _exit();
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _approving = false);
    }
  }

  Future<void> _reject(Loan loan) async {
    final reason = await _askReason(loan);
    if (reason == null || !mounted) return;
    setState(() {
      _rejecting = true;
      _error = null;
    });
    try {
      await ref.read(loanRepositoryProvider).reject(
            widget.loanId,
            reason: reason.isEmpty ? null : reason,
          );
      ref.invalidate(loanDetailProvider(widget.loanId));
      ref.invalidate(loanListProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loan rejected')),
      );
      _exit();
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _rejecting = false);
    }
  }

  void _exit() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.loanDetail(widget.loanId));
    }
  }

  /// Rejection reason prompt — resolves to the entered text, or null
  /// when cancelled.
  Future<String?> _askReason(Loan loan) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Reject ${loan.loanNo}'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Reason for rejection (optional)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          AppPrimaryButton(
            label: 'Reject',
            danger: true,
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(loanDetailProvider(widget.loanId));
    return AppPageScaffold(
      title: 'Loan approval',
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
        data: (loan) => _buildBody(context, loan),
      ),
    );
  }

  Widget _buildBody(BuildContext context, Loan loan) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final busy = _approving || _rejecting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) ...[
          Text(
            _error!,
            style: TextStyle(color: scheme.error),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        // ── Application summary ─────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    SizedBox(
                      width: 140,
                      child: Text(
                        'Loan',
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        loan.loanNo,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    AppStatusBadge(status: loan.status),
                  ],
                ),
              ),
              _row(context, 'Borrower', loan.borrowerName),
              _row(context, 'Product', loan.productName),
              _row(context, 'Principal', Formatters.peso(loan.principal)),
              _row(
                context,
                'Interest rate',
                Formatters.percent(loan.interestRate / 100),
              ),
              _row(context, 'Term', '${loan.termMonths} months'),
              _row(
                context,
                'Total payable',
                Formatters.peso(loan.totalPayable),
                emphasize: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        if (!_canApprove)
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'You do not have approval permission',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          )
        else
          Row(
            children: [
              Expanded(
                child: AppPrimaryButton(
                  label: 'Approve',
                  icon: Icons.check_circle_outline,
                  loading: _approving,
                  onPressed: busy ? null : () => _approve(loan),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: AppPrimaryButton(
                  label: 'Reject',
                  icon: Icons.cancel_outlined,
                  danger: true,
                  loading: _rejecting,
                  onPressed: busy ? null : () => _reject(loan),
                ),
              ),
            ],
          ),
        const SizedBox(height: AppSpacing.xl),
      ],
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
