import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/providers/app_providers.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/utils/list_query.dart';
import 'package:lending_app/core/utils/paginated.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/settings/data/settings_repository.dart';
import 'package:lending_app/features/settings/presentation/user_form_dialogs.dart';
import 'package:lending_app/shared/models/user.dart';

final _userQueryProvider = StateProvider.autoDispose<ListQuery>(
  (ref) => const ListQuery(),
);

final _usersProvider = FutureProvider.autoDispose<Paginated<AppUser>>((ref) {
  ref.watch(syncRevisionProvider);
  return ref
      .watch(settingsRepositoryProvider)
      .users(ref.watch(_userQueryProvider));
});

/// UserManagementPage — debounced search + paginated staff list.
class UserManagementPage extends ConsumerWidget {
  const UserManagementPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(_userQueryProvider);
    final users = ref.watch(_usersProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Users',
      maxWidth: AppDimensions.contentMaxWidth,
      floatingAction: FloatingActionButton.extended(
        onPressed: () async {
          final created = await showDialog<bool>(
            context: context,
            builder: (_) => const UserFormDialog(),
          );
          if (created == true) ref.invalidate(_usersProvider);
        },
        icon: const Icon(Icons.person_add_outlined, size: 20),
        label: const Text('New user'),
      ),
      onRefresh: () async {
        ref.invalidate(_usersProvider);
        await ref.read(_usersProvider.future);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSearchField(
            hint: 'Search name or email',
            onChanged: (v) => ref.read(_userQueryProvider.notifier).state =
                query.copyWith(search: v, page: 1),
          ),
          const SizedBox(height: AppSpacing.md),
          users.when(
            loading: () => const AppLoadingState(height: 300),
            error: (e, _) => AppErrorState(
              message: e.toString(),
              height: 300,
              onRetry: () => ref.invalidate(_usersProvider),
            ),
            data: (page) => page.items.isEmpty
                ? AppEmptyState(
                    title: 'No users found',
                    message: query.search.isEmpty
                        ? null
                        : 'No users match "${query.search}".',
                    icon: Icons.people_outline,
                    height: 300,
                  )
                : Column(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < page.items.length; i++) ...[
                              _UserTile(
                                user: page.items[i],
                                onTap: () async {
                                  final changed =
                                      await showModalBottomSheet<bool>(
                                        context: context,
                                        showDragHandle: true,
                                        builder: (_) => UserActionsSheet(
                                          user: page.items[i],
                                        ),
                                      );
                                  if (changed == true) {
                                    ref.invalidate(_usersProvider);
                                  }
                                },
                              ),
                              if (i < page.items.length - 1)
                                const Divider(height: 1),
                            ],
                          ],
                        ),
                      ),
                      AppPagination(
                        page: page.page,
                        lastPage: page.lastPage,
                        total: page.total,
                        perPage: page.perPage,
                        onPageChanged: (p) =>
                            ref.read(_userQueryProvider.notifier).state = query
                                .copyWith(page: p),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  const _UserTile({required this.user, this.onTap});

  final AppUser user;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final parts = user.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    final initials = parts.isEmpty
        ? '?'
        : parts.take(2).map((p) => p[0].toUpperCase()).join();

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: scheme.primaryContainer,
              child: Text(
                initials,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: user.disabled ? scheme.onSurfaceVariant : null,
                      decoration: user.disabled
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    user.email,
                    style: theme.textTheme.labelMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AppStatusBadge(
                  status: user.disabled ? 'inactive' : user.role,
                  label: user.disabled
                      ? 'Disabled'
                      : Formatters.titleCase(user.role),
                ),
                if (user.disabled) ...[
                  const SizedBox(height: 2),
                  Icon(Icons.block_outlined, size: 14, color: scheme.error),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
