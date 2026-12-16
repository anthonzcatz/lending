import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/providers/app_providers.dart';
import 'package:lending_app/core/theme/app_colors.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_skeleton.dart';
import 'package:lending_app/core/widgets/app_states.dart';

/// One entry in the organization audit trail.
class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    required this.action,
    required this.createdAt,
    this.subjectType,
    this.subjectId,
    this.meta,
    this.ipAddress,
    this.userAgent,
    this.userName,
    this.userRole,
  });

  final int id;
  final String action;
  final DateTime? createdAt;
  final String? subjectType;
  final int? subjectId;
  final Map<String, dynamic>? meta;
  final String? ipAddress;
  final String? userAgent;
  final String? userName;
  final String? userRole;

  String get module => action.split('.').first;

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>?;
    return AuditLogEntry(
      id: json['id'] as int,
      action: json['action'] as String? ?? '',
      subjectType: json['subject_type'] as String?,
      subjectId: json['subject_id'] as int?,
      meta: (json['meta'] as Map?)?.cast<String, dynamic>(),
      ipAddress: json['ip_address'] as String?,
      userAgent: json['user_agent'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      userName: user?['name'] as String?,
      userRole: user?['role'] as String?,
    );
  }
}

class AuditLogPage {
  const AuditLogPage({required this.items, required this.hasMore});

  final List<AuditLogEntry> items;
  final bool hasMore;
}

/// Filter state + paged fetch for GET /audit-logs.
class AuditLogFilter {
  const AuditLogFilter({this.module, this.page = 1});

  final String? module;
  final int page;

  AuditLogFilter copyWith({String? module, bool clearModule = false, int? page}) =>
      AuditLogFilter(
        module: clearModule ? null : (module ?? this.module),
        page: page ?? this.page,
      );
}

final auditModulesProvider = FutureProvider.autoDispose<List<String>>((ref) async {
  final res = await ref.watch(apiClientProvider).get('/audit-logs/modules');
  return ((res as Map?)?['data'] as List? ?? const [])
      .map((e) => e.toString())
      .toList();
});

final auditLogsProvider = FutureProvider.autoDispose
    .family<AuditLogPage, AuditLogFilter>((ref, filter) async {
  final query = StringBuffer('/audit-logs?page=${filter.page}&per_page=30');
  if (filter.module != null) query.write('&module=${filter.module}');
  final res = await ref.watch(apiClientProvider).get(query.toString());
  final map = res as Map<String, dynamic>;
  final rows = (map['data'] as List? ?? const [])
      .map((e) => AuditLogEntry.fromJson(e as Map<String, dynamic>))
      .toList();
  final meta = map['meta'] as Map<String, dynamic>? ?? const {};
  final hasMore = (meta['current_page'] as int? ?? 1) < (meta['last_page'] as int? ?? 1);
  return AuditLogPage(items: rows, hasMore: hasMore);
});

/// AuditLogsPage — security timeline of every sensitive action in the
/// organization: logins, money movements, configuration changes,
/// write-offs. Manager/admin only (server enforces audit.view).
class AuditLogsPage extends ConsumerStatefulWidget {
  const AuditLogsPage({super.key});

  @override
  ConsumerState<AuditLogsPage> createState() => _AuditLogsPageState();
}

class _AuditLogsPageState extends ConsumerState<AuditLogsPage> {
  String? _module;
  final _entries = <AuditLogEntry>[];
  int _page = 0;
  bool _hasMore = true;
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  Future<void> _reload() async {
    setState(() {
      _entries.clear();
      _page = 0;
      _hasMore = true;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    try {
      final result = await ref.read(auditLogsProvider(
        AuditLogFilter(module: _module, page: _page + 1),
      ).future);
      if (!mounted) return;
      setState(() {
        _page += 1;
        _entries.addAll(result.items);
        _hasMore = result.hasMore;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final modules = ref.watch(auditModulesProvider).valueOrNull ?? const <String>[];

    return AppPageScaffold(
      title: 'Audit trail',
      maxWidth: AppDimensions.contentMaxWidth,
      scrollable: false,
      onRefresh: _reload,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (modules.isNotEmpty)
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _ModuleChip(
                    label: 'All',
                    selected: _module == null,
                    onTap: () {
                      setState(() => _module = null);
                      _reload();
                    },
                  ),
                  for (final m in modules)
                    _ModuleChip(
                      label: m[0].toUpperCase() + m.substring(1),
                      selected: _module == m,
                      onTap: () {
                        setState(() => _module = m);
                        _reload();
                      },
                    ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: _error != null && _entries.isEmpty
                ? AppErrorState(
                    message: _error.toString(),
                    height: 300,
                    onRetry: _reload,
                  )
                : _entries.isEmpty && _loading
                    ? const AppSkeletonList(count: 6)
                    : _entries.isEmpty
                        ? const AppEmptyState(
                            title: 'No activity yet',
                            message: 'Actions by your team will appear here.',
                            icon: Icons.history_outlined,
                            height: 300,
                          )
                        : NotificationListener<ScrollNotification>(
                            onNotification: (n) {
                              if (n.metrics.pixels >= n.metrics.maxScrollExtent - 200) {
                                _loadMore();
                              }
                              return false;
                            },
                            child: ListView.builder(
                              itemCount: _entries.length + (_hasMore || _loading ? 1 : 0),
                              itemBuilder: (context, i) {
                                if (i >= _entries.length) {
                                  return const Padding(
                                    padding: EdgeInsets.all(AppSpacing.lg),
                                    child: Center(
                                      child: SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      ),
                                    ),
                                  );
                                }
                                return _AuditTile(
                                  entry: _entries[i],
                                  onTap: () => _showDetail(context, _entries[i]),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  void _showDetail(BuildContext context, AuditLogEntry entry) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final meta = entry.meta ?? const <String, dynamic>{};
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_humanize(entry.action), style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${entry.userName ?? 'System'} · ${Formatters.dateTime(entry.createdAt)}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.lg),
                _DetailRow(label: 'Action', value: entry.action),
                if (entry.subjectType != null)
                  _DetailRow(
                    label: 'Subject',
                    value: '${entry.subjectType} #${entry.subjectId}',
                  ),
                if (entry.userRole != null)
                  _DetailRow(label: 'Role', value: entry.userRole!),
                if (entry.ipAddress != null)
                  _DetailRow(label: 'IP address', value: entry.ipAddress!),
                if (entry.userAgent != null)
                  _DetailRow(label: 'Device', value: entry.userAgent!),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text('Details', style: theme.textTheme.labelLarge),
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final e in meta.entries)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: _MetaLine(entryKey: e.key, value: e.value),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  static String _humanize(String action) {
    final words = action.replaceAll('.', ' ').replaceAll('_', ' ');
    return words[0].toUpperCase() + words.substring(1);
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.entryKey, required this.value});

  final String entryKey;
  final Object? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (entryKey == 'changes' && value is Map) {
      final changes = value as Map;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final c in changes.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${c.key}: ',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    TextSpan(
                      text: _fmt(c.value is Map ? c.value['from'] : null),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    TextSpan(
                      text: ' → ${_fmt(c.value is Map ? c.value['to'] : c.value)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.success,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$entryKey: ',
            style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          TextSpan(
            text: _fmt(value),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  static String _fmt(Object? v) {
    if (v == null) return '—';
    if (v is Map || v is List) return v.toString();
    return v.toString();
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModuleChip extends StatelessWidget {
  const _ModuleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        visualDensity: VisualDensity.compact,
        labelStyle: TextStyle(
          fontSize: 12,
          color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _AuditTile extends StatelessWidget {
  const _AuditTile({required this.entry, required this.onTap});

  final AuditLogEntry entry;
  final VoidCallback onTap;

  (IconData, Color) _iconFor(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = scheme.brightness;
    return switch (entry.module) {
      'auth' => entry.action.contains('failed')
          ? (Icons.gpp_bad_outlined, AppColors.dangerAccentFor(brightness))
          : (Icons.key_outlined, scheme.onSurfaceVariant),
      'payment' => entry.action.contains('reversed')
          ? (Icons.undo_outlined, AppColors.dangerAccentFor(brightness))
          : (Icons.payments_outlined, AppColors.success),
      'loan' => entry.action.contains('written_off')
          ? (Icons.report_outlined, AppColors.dangerAccentFor(brightness))
          : (Icons.account_balance_outlined, scheme.primary),
      'capital' => (Icons.savings_outlined, scheme.primary),
      'profit' => (Icons.pie_chart_outline, scheme.primary),
      'expense' => (Icons.receipt_long_outlined, AppColors.warningAccentFor(brightness)),
      'settings' => (Icons.tune_outlined, AppColors.warningAccentFor(brightness)),
      'journal' => (Icons.menu_book_outlined, scheme.primary),
      'document' => (Icons.upload_file_outlined, scheme.onSurfaceVariant),
      'borrower' => (Icons.person_outline, scheme.primary),
      _ => (Icons.history_outlined, scheme.onSurfaceVariant),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (icon, color) = _iconFor(context);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.sm + 2,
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
                    _title(),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${entry.userName ?? 'System'}'
                    '${entry.ipAddress != null ? ' · ${entry.ipAddress}' : ''}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              entry.createdAt != null ? Formatters.dateTime(entry.createdAt) : '',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _title() {
    final words = entry.action.replaceAll('.', ' ').replaceAll('_', ' ');
    final base = words[0].toUpperCase() + words.substring(1);
    if (entry.subjectType != null && entry.subjectId != null) {
      return '$base · ${entry.subjectType} #${entry.subjectId}';
    }
    return base;
  }
}
