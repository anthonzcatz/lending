import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/providers/app_providers.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/settings/data/settings_repository.dart';
import 'package:lending_app/shared/models/organization.dart';

final _organizationProvider = FutureProvider.autoDispose<OrganizationSettings>((
  ref,
) {
  ref.watch(syncRevisionProvider);
  return ref.watch(settingsRepositoryProvider).organization();
});

/// OrganizationSettingsPage — organization profile with editable
/// name/timezone. Currency is display-only: the ledger is
/// peso-denominated throughout.
class OrganizationSettingsPage extends ConsumerWidget {
  const OrganizationSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final organization = ref.watch(_organizationProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AppPageScaffold(
      title: 'Organization',
      maxWidth: AppDimensions.contentMaxWidth,
      onRefresh: () async {
        ref.invalidate(_organizationProvider);
        await ref.read(_organizationProvider.future);
      },
      child: organization.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () => ref.invalidate(_organizationProvider),
        ),
        data: (org) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _LogoCard(org: org),
            const SizedBox(height: AppSpacing.lg),
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                children: [
                  _row(context, 'Name', org.name),
                  _row(context, 'Currency', org.currency),
                  _row(context, 'Timezone', org.timezone),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  final changed = await showDialog<bool>(
                    context: context,
                    builder: (_) => _OrganizationEditDialog(org: org),
                  );
                  if (changed == true) {
                    ref.invalidate(_organizationProvider);
                  }
                },
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit details'),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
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
                    'Currency is fixed to Philippine peso across the workspace.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
        ),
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
            child: Text(
              value.isEmpty ? '—' : value,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

/// Edit dialog for organization identity — name and timezone. Currency
/// is intentionally excluded: amounts are peso-denominated throughout
/// the ledger, so the label is informational only.
class _OrganizationEditDialog extends ConsumerStatefulWidget {
  const _OrganizationEditDialog({required this.org});

  final OrganizationSettings org;

  @override
  ConsumerState<_OrganizationEditDialog> createState() =>
      _OrganizationEditDialogState();
}

class _OrganizationEditDialogState
    extends ConsumerState<_OrganizationEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.org.name,
  );
  late final TextEditingController _timezone = TextEditingController(
    text: widget.org.timezone,
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _timezone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(settingsRepositoryProvider)
          .updateOrganization(
            name: _name.text.trim(),
            timezone: _timezone.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: const Text('Edit organization'),
      content: SizedBox(
        width: 360,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Business name'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _timezone,
                decoration: const InputDecoration(
                  labelText: 'Timezone',
                  hintText: 'Asia/Manila',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}

/// Logo management card — preview loaded through the authenticated
/// API (the logo endpoint is org-scoped, so a plain network image
/// can't load it), with upload and remove actions. The logo appears
/// on printed receipts and exported reports.
class _LogoCard extends ConsumerStatefulWidget {
  const _LogoCard({required this.org});

  final OrganizationSettings org;

  @override
  ConsumerState<_LogoCard> createState() => _LogoCardState();
}

class _LogoCardState extends ConsumerState<_LogoCard> {
  List<int>? _logoBytes;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bytes = await ref.read(settingsRepositoryProvider).logoBytes();
    if (mounted) {
      setState(() {
        _logoBytes = bytes;
        _loading = false;
      });
    }
  }

  Future<void> _pickAndUpload() async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
      withData: true,
    );
    final file = result?.files.firstOrNull;
    if (!mounted) return;
    if (file == null || file.bytes == null) return;
    if (file.bytes!.length > 2 * 1024 * 1024) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Logo must be under 2 MB')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(settingsRepositoryProvider)
          .uploadLogo(bytes: file.bytes!, filename: file.name);
      await _load();
      ref.invalidate(_organizationProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Logo updated')));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Upload failed: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    setState(() => _busy = true);
    try {
      await ref.read(settingsRepositoryProvider).removeLogo();
      await _load();
      ref.invalidate(_organizationProvider);
    } catch (_) {
      // Best-effort — the reload reflects the truth either way.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasLogo = widget.org.logoUrl != null;

    return Container(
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
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: _loading
                    ? const Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : (_logoBytes != null
                          ? Image.memory(
                              Uint8List.fromList(_logoBytes!),
                              fit: BoxFit.contain,
                            )
                          : Icon(
                              Icons.business_outlined,
                              color: scheme.onSurfaceVariant,
                            )),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.org.name.isEmpty
                          ? 'Organization'
                          : widget.org.name,
                      style: theme.textTheme.headlineSmall,
                    ),
                    Text(
                      widget.org.currency,
                      style: theme.textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'This logo appears on printed receipts and exported reports.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _pickAndUpload,
                icon: const Icon(Icons.upload_outlined, size: 18),
                label: Text(hasLogo ? 'Replace logo' : 'Upload logo'),
              ),
              if (hasLogo)
                TextButton.icon(
                  onPressed: _busy ? null : _remove,
                  icon: Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: scheme.error,
                  ),
                  label: Text('Remove', style: TextStyle(color: scheme.error)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
