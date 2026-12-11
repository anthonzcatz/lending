import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/settings/data/settings_repository.dart';

final _rolesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(settingsRepositoryProvider).roles();
});

/// RolePermissionPage — one card per role listing its permission keys
/// as chips. Payload keys: name, permissions:List.
class RolePermissionPage extends ConsumerWidget {
  const RolePermissionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(_rolesProvider);
    final theme = Theme.of(context);

    return AppPageScaffold(
      title: 'Roles & permissions',
      maxWidth: AppDimensions.contentMaxWidth,
      onRefresh: () async {
        ref.invalidate(_rolesProvider);
        await ref.read(_rolesProvider.future);
      },
      child: roles.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () => ref.invalidate(_rolesProvider),
        ),
        data: (items) => items.isEmpty
            ? const AppEmptyState(
                title: 'No roles defined',
                message: 'Roles are managed from the admin console.',
                icon: Icons.admin_panel_settings_outlined,
                height: 300,
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final role in items) ...[
                    _RoleCard(role: role),
                    const SizedBox(height: AppSpacing.itemGap),
                  ],
                  Text(
                    'Permissions are assigned per role by an administrator.',
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({required this.role});

  final Map<String, dynamic> role;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = role['name']?.toString() ?? 'Role';
    final permissions = (role['permissions'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            Formatters.titleCase(name),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          permissions.isEmpty
              ? Text(
                  'No permissions assigned',
                  style: theme.textTheme.bodySmall,
                )
              : Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final permission in permissions)
                      Chip(
                        label: Text(Formatters.titleCase(permission)),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
        ],
      ),
    );
  }
}
