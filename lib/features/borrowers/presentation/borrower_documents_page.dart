import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/borrowers/application/borrower_providers.dart';
import 'package:lending_app/features/borrowers/data/borrower_repository.dart';
import 'package:lending_app/shared/models/borrower.dart';

/// BorrowerDocumentsPage — documents attached to one borrower.
/// Uploads go through the multipart documents endpoint; downloads are
/// fetched as bytes, written to a temp file and opened externally.
class BorrowerDocumentsPage extends ConsumerStatefulWidget {
  const BorrowerDocumentsPage({super.key, required this.borrowerId});

  final int borrowerId;

  @override
  ConsumerState<BorrowerDocumentsPage> createState() =>
      _BorrowerDocumentsPageState();
}

class _BorrowerDocumentsPageState
    extends ConsumerState<BorrowerDocumentsPage> {
  bool _uploading = false;
  final Set<int> _downloading = {};

  static const _types = <(String, String)>[
    ('valid_id', 'Valid ID'),
    ('contract', 'Contract / agreement'),
    ('proof_of_billing', 'Proof of billing'),
    ('document', 'Other document'),
  ];

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _upload() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.first;
    if (file.size > 10 * 1024 * 1024) {
      _snack('Files must be 10 MB or smaller.');
      return;
    }
    final bytes = file.bytes;
    if (bytes == null) {
      _snack('Could not read the selected file.');
      return;
    }
    if (!mounted) return;

    final type = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                'Document type',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (final (value, label) in _types)
              ListTile(
                title: Text(label),
                onTap: () => Navigator.of(sheetContext).pop(value),
              ),
          ],
        ),
      ),
    );
    if (type == null || !mounted) return;

    setState(() => _uploading = true);
    try {
      await ref.read(borrowerRepositoryProvider).uploadDocument(
            widget.borrowerId,
            bytes: bytes,
            filename: file.name,
            type: type,
          );
      ref.invalidate(borrowerDocumentsProvider(widget.borrowerId));
      _snack('${file.name} uploaded');
    } on ApiException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _download(BorrowerDocument document) async {
    if (_downloading.contains(document.id)) return;
    setState(() => _downloading.add(document.id));
    try {
      final bytes = await ref
          .read(borrowerRepositoryProvider)
          .downloadDocumentBytes(document.id);
      final dir = await getTemporaryDirectory();
      final safeName = document.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final file = File('${dir.path}${Platform.pathSeparator}$safeName');
      await file.writeAsBytes(bytes, flush: true);
      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done) {
        _snack('No app available to open ${document.name}');
      }
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Could not open ${document.name}');
    } finally {
      if (mounted) setState(() => _downloading.remove(document.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final documents = ref.watch(borrowerDocumentsProvider(widget.borrowerId));
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Documents',
      maxWidth: AppDimensions.contentMaxWidth,
      onRefresh: () async {
        ref.invalidate(borrowerDocumentsProvider(widget.borrowerId));
        await ref.read(borrowerDocumentsProvider(widget.borrowerId).future);
      },
      floatingAction: FloatingActionButton.extended(
        onPressed: _uploading ? null : _upload,
        icon: _uploading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.upload_file_outlined, size: 20),
        label: Text(_uploading ? 'Uploading…' : 'Upload'),
      ),
      child: documents.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () =>
              ref.invalidate(borrowerDocumentsProvider(widget.borrowerId)),
        ),
        data: (items) => items.isEmpty
            ? const AppEmptyState(
                title: 'No documents',
                message: 'Upload IDs, contracts or supporting files.',
                icon: Icons.folder_open_outlined,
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
                      _DocumentTile(
                        document: items[i],
                        downloading:
                            _downloading.contains(items[i].id),
                        onDownload: () => _download(items[i]),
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

class _DocumentTile extends StatelessWidget {
  const _DocumentTile({
    required this.document,
    required this.downloading,
    required this.onDownload,
  });

  final BorrowerDocument document;
  final bool downloading;
  final VoidCallback onDownload;

  IconData _iconFor(String type) {
    final t = type.toLowerCase();
    if (t.contains('pdf')) return Icons.picture_as_pdf_outlined;
    if (t.contains('image') ||
        t.contains('photo') ||
        t.contains('jpg') ||
        t.contains('png')) {
      return Icons.image_outlined;
    }
    if (t.contains('contract') || t.contains('agreement')) {
      return Icons.description_outlined;
    }
    if (t.contains('id')) return Icons.badge_outlined;
    return Icons.insert_drive_file_outlined;
  }

  String _typeLabel(String type) => switch (type) {
        'valid_id' => 'Valid ID',
        'contract' => 'Contract',
        'proof_of_billing' => 'Proof of billing',
        'proof_of_income' => 'Proof of income',
        'photo' => 'Photo',
        _ => 'Document',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final size = document.sizeBytes == null
        ? null
        : '${(document.sizeBytes! / 1024).ceil()} KB';
    final subtitle = [
      _typeLabel(document.type),
      ?size,
      Formatters.date(document.uploadedAt),
    ].join('  ·  ');

    return Padding(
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
              _iconFor(document.type),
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
                  document.name,
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  subtitle,
                  style: theme.textTheme.labelMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          downloading
              ? const Padding(
                  padding: EdgeInsets.all(AppSpacing.sm),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  tooltip: 'Download',
                  onPressed: onDownload,
                  icon: const Icon(Icons.download_outlined, size: 20),
                  color: scheme.onSurfaceVariant,
                ),
        ],
      ),
    );
  }
}
