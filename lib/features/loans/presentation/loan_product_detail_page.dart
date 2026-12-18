import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/shared/models/loan.dart';

/// LoanProductDetailPage — §C5 template: header card, product terms
/// card and a shortcut to start an application with this product.
class LoanProductDetailPage extends ConsumerWidget {
  const LoanProductDetailPage({super.key, required this.productId});

  final int productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final canCreateLoans = user?.can('loans.create') ?? false;
    final canManageProducts =
        user != null && user.hasCentralAccess && user.can('settings.manage');
    final detail = ref.watch(loanProductDetailProvider(productId));
    return AppPageScaffold(
      title: 'Loan product',
      maxWidth: 860,
      onRefresh: () async =>
          ref.invalidate(loanProductDetailProvider(productId)),
      child: detail.when(
        loading: () => const AppLoadingState(height: 400),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 400,
          onRetry: () => ref.invalidate(loanProductDetailProvider(productId)),
        ),
        data: (p) => _Body(
          product: p,
          canCreateLoans: canCreateLoans,
          canManageProducts: canManageProducts,
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.product,
    required this.canCreateLoans,
    required this.canManageProducts,
  });

  final LoanProduct product;
  final bool canCreateLoans;
  final bool canManageProducts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Header card ─────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.inventory_2_outlined,
                  size: 26,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Text(product.name, style: theme.textTheme.headlineSmall),
              ),
              AppStatusBadge(
                status: product.isActive ? 'active' : 'closed',
                label: product.isActive ? 'Active' : 'Inactive',
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ── Product terms ───────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              if (product.description != null &&
                  product.description!.isNotEmpty)
                _row(context, 'Description', product.description!),
              _row(
                context,
                'Interest rate',
                Formatters.percent(product.interestRate / 100),
                emphasize: true,
              ),
              _row(
                context,
                'Interest type',
                Formatters.titleCase(product.interestType),
              ),
              _row(context, 'Term', '${product.termMonths} months'),
              _row(
                context,
                'Minimum amount',
                Formatters.peso(product.minAmount),
              ),
              _row(
                context,
                'Maximum amount',
                product.maxAmount > 0
                    ? Formatters.peso(product.maxAmount)
                    : 'No maximum',
              ),
              _row(
                context,
                'Penalty rate',
                Formatters.percent(product.penaltyRate / 100),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),

        // ── Quick links ─────────────────────────────────────────────
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            if (canManageProducts)
              ActionChip(
                avatar: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit product'),
                onPressed: () =>
                    context.push(Routes.loanProductEdit(product.id)),
              ),
            if (canCreateLoans && product.isActive)
              ActionChip(
                avatar: const Icon(Icons.add_card_outlined, size: 16),
                label: const Text('Apply with this product'),
                onPressed: () =>
                    context.push('${Routes.loanApply}?product=${product.id}'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool emphasize = false,
  }) {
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
