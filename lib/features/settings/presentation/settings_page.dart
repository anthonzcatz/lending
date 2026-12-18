import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/theme/theme_mode_controller.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';

/// SettingsPage — grouped menu of every settings destination.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final centralSettings = user != null && user.hasCentralAccess;

    return AppPageScaffold(
      title: 'Settings',
      maxWidth: AppDimensions.contentMaxWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (centralSettings) ...[
            _SettingsSection(
              title: 'Workspace',
              tiles: [
                const _SettingsTile(
                  icon: Icons.business_outlined,
                  label: 'Organization',
                  route: Routes.organizationSettings,
                ),
                const _SettingsTile(
                  icon: Icons.store_outlined,
                  label: 'Branch management',
                  route: Routes.branchManagement,
                ),
              ],
            ),
            SizedBox(height: AppSpacing.sectionGap),
          ],
          _SettingsSection(
            title: 'Team',
            tiles: [
              _SettingsTile(
                icon: Icons.people_outline,
                label: 'User management',
                route: Routes.userManagement,
              ),
              _SettingsTile(
                icon: Icons.admin_panel_settings_outlined,
                label: 'Roles & permissions',
                route: Routes.rolePermissions,
              ),
            ],
          ),
          SizedBox(height: AppSpacing.sectionGap),
          if (centralSettings) ...[
            _SettingsSection(
              title: 'Lending rules',
              tiles: [
                const _SettingsTile(
                  icon: Icons.warning_amber_outlined,
                  label: 'Penalty configuration',
                  route: Routes.penaltyConfiguration,
                ),
              ],
            ),
            SizedBox(height: AppSpacing.sectionGap),
          ],
          _SettingsSection(title: 'Preferences', tiles: [_AppearanceTile()]),
          SizedBox(height: AppSpacing.sectionGap),
          _SettingsSection(
            title: 'Account',
            tiles: [
              if (centralSettings)
                const _SettingsTile(
                  icon: Icons.workspace_premium_outlined,
                  label: 'Subscription',
                  route: Routes.subscription,
                ),
              const _SettingsTile(
                icon: Icons.lock_outline,
                label: 'Security',
                route: Routes.securitySettings,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.tiles});

  final String title;
  final List<Widget> tiles;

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

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.label,
    required this.route,
  });

  final IconData icon;
  final String label;
  final String route;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: () => context.push(route),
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
                color: scheme.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: scheme.primary),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: Text(label, style: theme.textTheme.titleSmall)),
            Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

/// Theme mode picker — opens a bottom sheet with light/dark/system
/// choices persisted by [ThemeModeController].
class _AppearanceTile extends ConsumerWidget {
  const _AppearanceTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mode = ref.watch(themeModeProvider);
    final label = switch (mode) {
      ThemeMode.light => 'Light',
      ThemeMode.dark => 'Dark',
      ThemeMode.system => 'System',
    };

    return InkWell(
      onTap: () => _pickThemeMode(context, ref),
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
                color: scheme.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.contrast_outlined,
                size: 18,
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text('Appearance', style: theme.textTheme.titleSmall),
            ),
            Text(label, style: theme.textTheme.bodySmall),
            const SizedBox(width: AppSpacing.xs),
            Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

Future<void> _pickThemeMode(BuildContext context, WidgetRef ref) async {
  final current = ref.read(themeModeProvider);
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Text(
                'Appearance',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (final (mode, label, hint, icon) in [
              (
                ThemeMode.light,
                'Light',
                'Always use the light theme',
                Icons.light_mode_outlined,
              ),
              (
                ThemeMode.dark,
                'Dark',
                'Always use the dark theme',
                Icons.dark_mode_outlined,
              ),
              (
                ThemeMode.system,
                'System',
                'Follow the device setting',
                Icons.settings_suggest_outlined,
              ),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                subtitle: Text(hint),
                trailing: mode == current
                    ? Icon(
                        Icons.check_circle,
                        color: Theme.of(sheetContext).colorScheme.primary,
                      )
                    : null,
                onTap: () {
                  ref.read(themeModeProvider.notifier).setMode(mode);
                  Navigator.pop(sheetContext);
                },
              ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      );
    },
  );
}
