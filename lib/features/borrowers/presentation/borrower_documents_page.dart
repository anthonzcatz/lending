import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/borrowers/application/borrower_providers.dart';
import 'package:lending_app/shared/models/borrower.dart';

/// BorrowerDocumentsPage — documents attached to one borrower.
/// Download/upload are stubbed to API messages until the documents
/// endpoints are wired to file transfer.
class BorrowerDocumentsPage extends ConsumerWidget {
  const BorrowerDocumentsPage({super.key, required this.borrowerId});

  final int borrowerId;

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final documents = ref.watch(borrowerDocumentsProvider(borrowerId));
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Documents',
      maxWidth: AppDimensions.contentMaxWidth,
      onRefresh: () async {
        ref.invalidate(borrowerDocumentsProvider(borrowerId));
        await ref.read(borrowerDocumentsProvider(borrowerId).future);
      },
      floatingAction: FloatingActionButton.extended(
        onPressed: () =>
            _snack(context, 'Upload uses the API documents endpoint'),
        icon: const Icon(Icons.upload_file_outlined, size: 20),
        label: const Text('Upload'),
      ),
      child: documents.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () =>
              ref.invalidate(borrowerDocumentsProvider(borrowerId)),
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
                        onDownload: () =>
                            _snack(context, 'Download via API'),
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
  const _DocumentTile({required this.document, required this.onDownload});

  final BorrowerDocument document;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final size = document.sizeBytes == null
        ? null
        : '${(document.sizeBytes! / 1024).ceil()} KB';
    final subtitle = [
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
          IconButton(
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
