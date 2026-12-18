import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/widgets/app_dialogs.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';

/// MorePage — primary destination. Permission-aware menu grouped into
/// Investors / Accounting / Reports / System sections; entries are shown
/// only when the signed-in user has the matching server-side permission.
class MorePage extends ConsumerWidget {
  const MorePage({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Sign out?',
      message: 'You will need to sign in again to access your workspace.',
      confirmLabel: 'Sign out',
      danger: true,
    );
    if (!confirmed) return;
    await ref.read(authControllerProvider.notifier).logout();
    if (context.mounted) context.go(Routes.login);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final centralAccess = user?.hasCentralAccess ?? false;
    final canViewInvestors =
        centralAccess && (user?.can('investors.view') ?? false);
    final canViewAccounting =
        centralAccess && (user?.can('accounting.view') ?? false);
    final canViewExpenses = user?.can('expenses.view') ?? false;
    final canViewReports = user?.can('reports.view') ?? false;
    final canViewAudit = centralAccess && (user?.can('audit.view') ?? false);
    final canManageSettings = user?.can('settings.manage') ?? false;

    return AppPageScaffold(
      title: 'More',
      showBack: false,
      maxWidth: AppDimensions.contentMaxWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (canViewInvestors)
            _MenuSection(
              title: 'Investors',
              tiles: [
                _MenuTile(
                  icon: Icons.savings_outlined,
                  label: 'Investors',
                  onTap: () => context.push(Routes.investors),
                ),
                _MenuTile(
                  icon: Icons.pie_chart_outline,
                  label: 'Profit sharing',
                  onTap: () => context.push(Routes.profitSharing),
                ),
                _MenuTile(
                  icon: Icons.account_tree_outlined,
                  label: 'Profit allocation',
                  onTap: () => context.push(Routes.profitAllocation),
                ),
                _MenuTile(
                  icon: Icons.payments_outlined,
                  label: 'Profit distribution',
                  onTap: () => context.push(Routes.profitDistribution),
                ),
              ],
            ),
          if (canViewAccounting || canViewExpenses || canViewReports) ...[
            const SizedBox(height: AppSpacing.sectionGap),
            _MenuSection(
              title: 'Accounting',
              tiles: [
                if (canViewAccounting)
                  _MenuTile(
                    icon: Icons.dashboard_outlined,
                    label: 'Dashboard',
                    onTap: () => context.push(Routes.accounting),
                  ),
                if (canViewExpenses)
                  _MenuTile(
                    icon: Icons.receipt_long_outlined,
                    label: 'Expenses',
                    onTap: () => context.push(Routes.expenses),
                  ),
                if (canViewAccounting)
                  _MenuTile(
                    icon: Icons.account_balance_outlined,
                    label: 'Banking',
                    onTap: () => context.push(Routes.bankAccounts),
                  ),
              ],
            ),
            if (canViewReports) ...[
              const SizedBox(height: AppSpacing.sectionGap),
              _MenuSection(
                title: 'Reports',
                tiles: [
                  _MenuTile(
                    icon: Icons.bar_chart_outlined,
                    label: 'Reports',
                    onTap: () => context.push(Routes.reports),
                  ),
                ],
              ),
            ],
          ],
          const SizedBox(height: AppSpacing.sectionGap),
          _MenuSection(
            title: 'System',
            tiles: [
              _MenuTile(
                icon: Icons.notifications_outlined,
                label: 'Notifications',
                onTap: () => context.push(Routes.notifications),
              ),
              if (canViewAudit)
                _MenuTile(
                  icon: Icons.policy_outlined,
                  label: 'Audit trail',
                  onTap: () => context.push(Routes.auditLogs),
                ),
              if (canManageSettings)
                _MenuTile(
                  icon: Icons.settings_outlined,
                  label: 'Settings',
                  onTap: () => context.push(Routes.settings),
                ),
              _MenuTile(
                icon: Icons.logout_outlined,
                label: 'Sign out',
                destructive: true,
                onTap: () => _signOut(context, ref),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Section header + bordered container holding menu tiles.
class _MenuSection extends StatelessWidget {
  const _MenuSection({required this.title, required this.tiles});

  final String title;
  final List<_MenuTile> tiles;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Text(title, style: theme.textTheme.labelMedium),
        ),
        Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                tiles[i],
                if (i < tiles.length - 1) const Divider(height: 1),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Single menu row: leading icon container + title + chevron.
class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = destructive ? scheme.error : scheme.primary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: destructive ? scheme.error : null,
                ),
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
