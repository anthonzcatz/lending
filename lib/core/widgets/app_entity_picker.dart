import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import 'app_fields.dart';

/// Signature for the async loader used by [AppEntityPicker]. Receives the
/// current search query and returns the matching items.
typedef EntityLoader<T> = Future<List<T>> Function(String query);

/// Searchable entity picker (borrowers, loans, investors, …).
///
/// Renders like [AppDropdown] — label above, bordered field — but opens a
/// modal bottom sheet with a debounced [AppSearchField] backed by an
/// async [loader]. Integrates with [Form] via [FormField] so `validator`
/// works the same way as the other app fields.
class AppEntityPicker<T> extends StatelessWidget {
  const AppEntityPicker({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.loader,
    required this.itemTitle,
    this.itemSubtitle,
    this.itemTrailing,
    this.required = false,
    this.validator,
    this.hint = 'Select',
    this.searchHint = 'Search',
    this.emptyLabel = 'No results',
    this.enabled = true,
  });

  final String label;
  final T? value;
  final ValueChanged<T> onChanged;
  final EntityLoader<T> loader;
  final String Function(T item) itemTitle;
  final String? Function(T item)? itemSubtitle;
  final Widget? Function(T item)? itemTrailing;
  final bool required;
  final String? Function(T?)? validator;
  final String hint;
  final String searchHint;
  final String emptyLabel;
  final bool enabled;

  Future<void> _openPicker(BuildContext context, FormFieldState<T> field) async {
    final picked = await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _EntityPickerSheet<T>(
        title: label,
        loader: loader,
        itemTitle: itemTitle,
        itemSubtitle: itemSubtitle,
        itemTrailing: itemTrailing,
        searchHint: searchHint,
        emptyLabel: emptyLabel,
      ),
    );
    if (picked != null) {
      field.didChange(picked);
      onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: theme.textTheme.titleSmall),
            if (required)
              Text(' *', style: TextStyle(color: theme.colorScheme.error)),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        FormField<T>(
          initialValue: value,
          validator: validator,
          builder: (field) {
            final selected = value;
            final subtitle =
                selected == null ? null : itemSubtitle?.call(selected);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: enabled ? () => _openPicker(context, field) : null,
                  borderRadius: BorderRadius.circular(10),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      hintText: hint,
                      suffixIcon:
                          const Icon(Icons.arrow_drop_down, size: 22),
                      errorText: field.errorText,
                      enabled: enabled,
                    ),
                    child: selected == null
                        ? Text(
                            hint,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                itemTitle(selected),
                                style: theme.textTheme.bodyMedium,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (subtitle != null && subtitle.isNotEmpty)
                                Text(
                                  subtitle,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color:
                                        theme.colorScheme.onSurfaceVariant,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// The modal bottom sheet content for [AppEntityPicker].
class _EntityPickerSheet<T> extends StatefulWidget {
  const _EntityPickerSheet({
    required this.title,
    required this.loader,
    required this.itemTitle,
    this.itemSubtitle,
    this.itemTrailing,
    required this.searchHint,
    required this.emptyLabel,
  });

  final String title;
  final EntityLoader<T> loader;
  final String Function(T item) itemTitle;
  final String? Function(T item)? itemSubtitle;
  final Widget? Function(T item)? itemTrailing;
  final String searchHint;
  final String emptyLabel;

  @override
  State<_EntityPickerSheet<T>> createState() => _EntityPickerSheetState<T>();
}

class _EntityPickerSheetState<T> extends State<_EntityPickerSheet<T>> {
  String _query = '';
  Future<List<T>>? _future;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  void _search(String query) {
    final requestId = ++_requestId;
    setState(() {
      _query = query;
      _future = widget.loader(query).then((items) {
        // Drop stale responses when a newer search superseded this one.
        if (requestId != _requestId) return items;
        return items;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
              ),
              child: Text(
                'Select ${widget.title.toLowerCase()}',
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
              ),
              child: AppSearchField(
                hint: widget.searchHint,
                onChanged: _search,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: FutureBuilder<List<T>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _SheetMessage(
                      icon: Icons.error_outline,
                      message: 'Failed to load results.',
                      actionLabel: 'Retry',
                      onAction: () => _search(_query),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    );
                  }
                  final items = snapshot.data!;
                  if (items.isEmpty) {
                    return _SheetMessage(
                      icon: Icons.search_off_outlined,
                      message: widget.emptyLabel,
                    );
                  }
                  return ListView.separated(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, indent: 16, endIndent: 16),
                    itemBuilder: (context, i) {
                      final item = items[i];
                      return ListTile(
                        title: Text(widget.itemTitle(item)),
                        subtitle: widget.itemSubtitle == null
                            ? null
                            : _subtitle(item),
                        trailing: widget.itemTrailing?.call(item),
                        onTap: () => Navigator.of(context).pop(item),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget? _subtitle(T item) {
    final text = widget.itemSubtitle?.call(item);
    if (text == null || text.isEmpty) return null;
    return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis);
  }
}

class _SheetMessage extends StatelessWidget {
  const _SheetMessage({
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: AppSpacing.sm),
          Text(message, style: theme.textTheme.bodyMedium),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}
