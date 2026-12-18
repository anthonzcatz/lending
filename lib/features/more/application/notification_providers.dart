import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/providers/app_providers.dart';
import 'package:lending_app/shared/models/organization.dart';

final notificationsProvider = FutureProvider.autoDispose<List<AppNotification>>(
  (ref) async {
    ref.watch(syncRevisionProvider);
    final res = await ref.watch(apiClientProvider).get('/notifications');
    return ((res as Map?)?['data'] as List? ?? res as List? ?? const [])
        .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
        .toList();
  },
);
