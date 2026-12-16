import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';

/// ReportsDashboardPage — grid of report category cards.
class ReportsDashboardPage extends StatelessWidget {
  const ReportsDashboardPage({super.key});

  static const _cards = [
    (
      icon: Icons.payments_outlined,
      title: 'Loans',
      description: 'Releases, balances and status breakdown',
      route: Routes.loanReports,
    ),
    (
      icon: Icons.account_balance_wallet_outlined,
      title: 'Collections',
      description: 'Payments received and collector performance',
      route: Routes.collectionReports,
    ),
    (
      icon: Icons.savings_outlined,
      title: 'Investors',
      description: 'Capital, contributions and returns',
      route: Routes.investorReports,
    ),
    (
      icon: Icons.account_balance_outlined,
      title: 'Financial',
      description: 'Income, expenses and cash position',
      route: Routes.financialReports,
    ),
    (
      icon: Icons.trending_up_outlined,
      title: 'Profitability',
      description: 'Margins and profit by product and branch',
      route: Routes.profitabilityReports,
    ),
    (
      icon: Icons.shield_outlined,
      title: 'Portfolio at Risk',
      description: 'PAR 30/60/90 ratios and aging breakdown',
      route: Routes.parReports,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: 'Reports',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= AppDimensions.mediumMax
              ? 3
              : constraints.maxWidth >= 520
                  ? 2
                  : 1;
          final width = (constraints.maxWidth -
                  (columns - 1) * AppSpacing.lg) /
              columns;
          return Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.lg,
            children: [
              for (final card in _cards)
                SizedBox(
                  width: width,
                  child: _ReportCard(
                    icon: card.icon,
                    title: card.title,
                    description: card.description,
                    route: card.route,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.route,
  });

  final IconData icon;
  final String title;
  final String description;
  final String route;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => context.push(route),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: scheme.primary),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(title, style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                description,
                style: theme.textTheme.bodySmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
