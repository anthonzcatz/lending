import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/providers/app_providers.dart';
import 'package:lending_app/core/theme/app_colors.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/shared/models/organization.dart';

final notificationsProvider =
    FutureProvider.autoDispose<List<AppNotification>>((ref) async {
  final res = await ref.watch(apiClientProvider).get('/notifications');
  return ((res as Map?)?['data'] as List? ?? res as List? ?? const [])
      .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
      .toList();
});

/// NotificationsPage — inbox-style list fed by GET /notifications.
/// Type drives a semantic icon color; unread items are bold.
class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Notifications',
      maxWidth: AppDimensions.contentMaxWidth,
      onRefresh: () async {
        ref.invalidate(notificationsProvider);
        await ref.read(notificationsProvider.future);
      },
      child: notifications.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () => ref.invalidate(notificationsProvider),
        ),
        data: (items) => items.isEmpty
            ? const AppEmptyState(
                title: 'No notifications',
                message: 'You are all caught up.',
                icon: Icons.notifications_outlined,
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
                      _NotificationTile(notification: items[i]),
                      if (i < items.length - 1) const Divider(height: 1),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.notification});

  final AppNotification notification;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (icon, color) = switch (notification.type.toLowerCase()) {
      'warning' || 'due_reminder' => (
          Icons.warning_amber_outlined,
          AppColors.warningAccentFor(scheme.brightness),
        ),
      'danger' || 'error' || 'alert' || 'overdue_alert' || 'payment_reversed' => (
          Icons.error_outline,
          AppColors.dangerAccentFor(scheme.brightness),
        ),
      'success' || 'payment_posted' || 'loan_approved' || 'loan_settled' => (
          Icons.check_circle_outline,
          AppColors.successAccentFor(scheme.brightness),
        ),
      _ => (
          Icons.info_outline,
          AppColors.infoAccentFor(scheme.brightness),
        ),
    };
    final unread = !notification.read;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  notification.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight:
                        unread ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                if (notification.body.isNotEmpty)
                  Text(
                    notification.body,
                    style: theme.textTheme.bodySmall,
                  ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  Formatters.relative(notification.createdAt),
                  style: theme.textTheme.labelMedium,
                ),
              ],
            ),
          ),
          if (unread)
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(top: AppSpacing.xs),
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
        ],
      ),
    );
  }
}
