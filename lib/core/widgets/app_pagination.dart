import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';

/// Pagination footer — page numbers + totals for server-paginated lists.
class AppPagination extends StatelessWidget {
  const AppPagination({
    super.key,
    required this.page,
    required this.lastPage,
    required this.total,
    required this.onPageChanged,
    this.perPage = 20,
  });

  final int page;
  final int lastPage;
  final int total;
  final int perPage;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    if (lastPage <= 1) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final from = total == 0 ? 0 : (page - 1) * perPage + 1;
    final to = (page * perPage).clamp(0, total);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '$from\u2013$to of $total',
            style: theme.textTheme.labelMedium,
          ),
          Row(
            children: [
              IconButton(
                onPressed: page > 1 ? () => onPageChanged(page - 1) : null,
                icon: const Icon(Icons.chevron_left),
                visualDensity: VisualDensity.compact,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Text(
                  'Page $page of $lastPage',
                  style: theme.textTheme.labelLarge,
                ),
              ),
              IconButton(
                onPressed:
                    page < lastPage ? () => onPageChanged(page + 1) : null,
                icon: const Icon(Icons.chevron_right),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
