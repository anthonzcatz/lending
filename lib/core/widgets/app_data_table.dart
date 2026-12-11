import 'package:flutter/material.dart';

import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

/// Column definition for [AppDataTable].
class AppTableColumn {
  const AppTableColumn({
    required this.label,
    required this.value,
    this.numeric = false,
    this.flex = 1,
  });

  final String label;
  final String Function(Map<String, dynamic> row) value;
  final bool numeric;
  final int flex;
}

/// Lightweight responsive table — compact width scrolls horizontally,
/// expanded renders full-width rows.
class AppDataTable extends StatelessWidget {
  const AppDataTable({
    super.key,
    required this.columns,
    required this.rows,
    this.onRowTap,
    this.minWidth = 560,
  });

  final List<AppTableColumn> columns;
  final List<Map<String, dynamic>> rows;
  final ValueChanged<Map<String, dynamic>>? onRowTap;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ClipRRect(
      borderRadius: AppRadius.cardRadius,
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: AppRadius.cardRadius,
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: minWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  color: scheme.surfaceContainerHighest,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      for (final col in columns)
                        SizedBox(
                          width: 140 * col.flex.toDouble(),
                          child: Text(
                            col.label,
                            style: theme.textTheme.labelMedium,
                            textAlign:
                                col.numeric ? TextAlign.right : TextAlign.left,
                          ),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                for (final row in rows)
                  InkWell(
                    onTap: onRowTap == null ? null : () => onRowTap!(row),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: scheme.outlineVariant),
                        ),
                      ),
                      child: Row(
                        children: [
                          for (final col in columns)
                            SizedBox(
                              width: 140 * col.flex.toDouble(),
                              child: Text(
                                col.value(row),
                                style: theme.textTheme.bodyMedium,
                                textAlign: col.numeric
                                    ? TextAlign.right
                                    : TextAlign.left,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
