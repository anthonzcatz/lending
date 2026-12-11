import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/settings/data/settings_repository.dart';

final _subscriptionProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.watch(settingsRepositoryProvider).subscription();
});

/// SubscriptionPage — plan card + status + renewal + seat usage from
/// GET /settings/subscription. Keys are read defensively.
class SubscriptionPage extends ConsumerWidget {
  const SubscriptionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subscription = ref.watch(_subscriptionProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AppPageScaffold(
      title: 'Subscription',
      maxWidth: AppDimensions.contentMaxWidth,
      onRefresh: () async {
        ref.invalidate(_subscriptionProvider);
        await ref.read(_subscriptionProvider.future);
      },
      child: subscription.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () => ref.invalidate(_subscriptionProvider),
        ),
        data: (sub) {
          final planRaw = sub['plan'];
          var plan = planRaw is Map
              ? (planRaw['name'] ?? '').toString()
              : (planRaw ?? '').toString();
          if (plan.isEmpty) plan = 'Subscription';
          final status = sub['status']?.toString() ?? 'active';
          final renewsAt = sub['renews_at']?.toString();
          final seatsUsed = (sub['seats_used'] as num?)?.toInt();
          final seatsTotal = (sub['seats_total'] as num?)?.toInt();
          final seats = seatsTotal == null
              ? (seatsUsed?.toString() ?? '—')
              : '${seatsUsed ?? 0} of $seatsTotal';

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            plan,
                            style: theme.textTheme.headlineSmall,
                          ),
                        ),
                        AppStatusBadge(status: status),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _row(
                      context,
                      'Renewal date',
                      Formatters.apiDate(renewsAt),
                    ),
                    _row(context, 'Seats used', seats),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xxl),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Plan changes and billing are handled by support.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value) {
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
            child: Text(value, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
