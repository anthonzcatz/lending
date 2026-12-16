import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../utils/formatters.dart';

/// Single selectable filter option (status, branch, product, method).
class AppFilterOption {
  const AppFilterOption({
    required this.key,
    required this.label,
    required this.options,
    this.selected,
  });

  final String key;
  final String label;
  final List<String> options;
  final String? selected;
}

/// Collapsible filter panel — server-side filters per spec.
class AppFilterPanel extends StatelessWidget {
  const AppFilterPanel({
    super.key,
    required this.filters,
    required this.values,
    required this.onChanged,
    this.onClear,
  });

  final List<AppFilterOption> filters;
  final Map<String, String> values;
  final ValueChanged<Map<String, String>> onChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasActive = values.values.any((v) => v.isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final filter in filters) ...[
          Row(
            children: [
              Text(filter.label, style: theme.textTheme.labelMedium),
              const Spacer(),
              if (hasActive && filter == filters.last && onClear != null)
                TextButton(
                  onPressed: onClear,
                  child: const Text('Clear all'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in filter.options) ...[
                  ChoiceChip(
                    label: Text(Formatters.titleCase(option)),
                    selected: values[filter.key] == option,
                    onSelected: (selected) {
                      final next = Map<String, String>.from(values);
                      next[filter.key] = selected ? option : '';
                      onChanged(next);
                    },
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      ],
    );
  }
}
