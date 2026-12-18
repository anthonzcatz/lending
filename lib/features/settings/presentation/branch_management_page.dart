import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/providers/app_providers.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/settings/data/settings_repository.dart';
import 'package:lending_app/features/settings/presentation/branch_form_dialog.dart';
import 'package:lending_app/shared/models/organization.dart';

final _branchesProvider = FutureProvider.autoDispose<List<Branch>>((ref) {
  ref.watch(syncRevisionProvider);
  return ref.watch(settingsRepositoryProvider).branches();
});

/// BranchManagementPage — list of branches with the main branch
/// flagged. Pull-to-refresh reloads from GET /branches.
class BranchManagementPage extends ConsumerWidget {
  const BranchManagementPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branches = ref.watch(_branchesProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Branches',
      maxWidth: AppDimensions.contentMaxWidth,
      floatingAction: FloatingActionButton.extended(
        onPressed: () async {
          final created = await showDialog<bool>(
            context: context,
            builder: (_) => const BranchFormDialog(),
          );
          if (created == true) ref.invalidate(_branchesProvider);
        },
        icon: const Icon(Icons.add_outlined, size: 20),
        label: const Text('New branch'),
      ),
      onRefresh: () async {
        ref.invalidate(_branchesProvider);
        await ref.read(_branchesProvider.future);
      },
      child: branches.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () => ref.invalidate(_branchesProvider),
        ),
        data: (items) => items.isEmpty
            ? const AppEmptyState(
                title: 'No branches',
                message: 'Add your first branch with the button below.',
                icon: Icons.store_outlined,
                height: 300,
              )
            : Container(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      _BranchTile(
                        branch: items[i],
                        onEdit: () async {
                          final changed = await showDialog<bool>(
                            context: context,
                            builder: (_) => BranchFormDialog(branch: items[i]),
                          );
                          if (changed == true) {
                            ref.invalidate(_branchesProvider);
                          }
                        },
                      ),
                      if (i < items.length - 1) const Divider(height: 1),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

class _BranchTile extends StatelessWidget {
  const _BranchTile({required this.branch, this.onEdit});

  final Branch branch;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onEdit,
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
                Icons.store_outlined,
                size: 18,
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    branch.name,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    'Branch #${branch.id}',
                    style: theme.textTheme.labelMedium,
                  ),
                ],
              ),
            ),
            if (branch.isMain)
              const AppStatusBadge(status: 'active', label: 'Main')
            else if (onEdit != null)
              Icon(
                Icons.edit_outlined,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}
