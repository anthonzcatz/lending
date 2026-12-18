import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/providers/app_providers.dart';

/// Near-real-time shared-data synchronization for multi-user operation.
///
/// Hostinger shared hosting cannot keep WebSocket workers open, so the
/// app uses a compact aggregate revision endpoint instead. The response
/// contains no operational records — only a hash of scoped counts and
/// timestamps. When another user changes shared data, the revision moves
/// and data providers refetch while preserving the current screen state.
class RealtimeSync extends ConsumerStatefulWidget {
  const RealtimeSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<RealtimeSync> createState() => _RealtimeSyncState();
}

class _RealtimeSyncState extends ConsumerState<RealtimeSync>
    with WidgetsBindingObserver {
  static const _interval = Duration(seconds: 20);

  Timer? _timer;
  String? _lastRevision;
  bool _inFlight = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPolling();
    WidgetsBinding.instance.addPostFrameCallback((_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      _poll();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _startPolling() {
    _timer ??= Timer.periodic(_interval, (_) => _poll());
  }

  Future<void> _poll() async {
    if (_inFlight || !mounted) return;
    _inFlight = true;
    try {
      final response = await ref
          .read(apiClientProvider)
          .get('/sync/status', timeout: const Duration(seconds: 8));
      final data = response is Map ? response['data'] : null;
      final revision = data is Map ? data['revision']?.toString() : null;
      if (revision == null || revision.isEmpty) return;

      final changed = _lastRevision != null && revision != _lastRevision;
      _lastRevision = revision;
      if (changed && mounted) {
        ref.read(syncRevisionProvider.notifier).state = revision;
      }
    } catch (_) {
      // Sync is opportunistic: offline/server errors are already surfaced
      // by the user's actual action and must never interrupt the shell.
    } finally {
      _inFlight = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
