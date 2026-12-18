import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:lending_app/core/theme/app_colors.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/shared/models/loan.dart';

class ScheduleInstallmentTile extends StatelessWidget {
  const ScheduleInstallmentTile({
    super.key,
    required this.row,
    required this.selectable,
    required this.selected,
    this.amountController,
    this.onSelected,
    this.onAmountChanged,
    this.onUseFullAmount,
  });

  final LoanSchedule row;
  final bool selectable;
  final bool selected;
  final TextEditingController? amountController;
  final ValueChanged<bool>? onSelected;
  final ValueChanged<String>? onAmountChanged;
  final VoidCallback? onUseFullAmount;

  String get _status {
    if (row.isRestructured) return 'restructured';
    if (row.balance <= 0.005) return 'paid';
    if (row.isOverdue) return 'overdue';
    if (row.amountPaid > 0.005) return 'partial';
    return 'pending';
  }

  String? _amountError() {
    final value = double.tryParse(amountController?.text ?? '');
    if (value == null || value < 0.01) {
      return 'Enter an amount above zero.';
    }
    if (value > row.balance + 0.005) {
      return 'Maximum is ${Formatters.peso(row.balance)}.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isOverdue = row.isOverdue;

    return Container(
      color: isOverdue ? scheme.errorContainer.withValues(alpha: 0.28) : null,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (selectable)
                Checkbox(
                  value: selected,
                  onChanged: (value) => onSelected?.call(value ?? false),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  child: Icon(
                    row.isRestructured
                        ? Icons.alt_route_outlined
                        : row.balance <= 0.005
                        ? Icons.check_circle_outline
                        : isOverdue
                        ? Icons.error_outline
                        : Icons.schedule_outlined,
                    color: row.isRestructured
                        ? scheme.onSurfaceVariant
                        : row.balance <= 0.005
                        ? AppColors.successAccentFor(scheme.brightness)
                        : isOverdue
                        ? AppColors.dangerAccentFor(scheme.brightness)
                        : scheme.onSurfaceVariant,
                    size: 22,
                  ),
                ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Installment ${row.installmentNo}',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      'Due ${Formatters.date(row.dueDate)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              AppStatusBadge(status: _status),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 52, top: AppSpacing.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Scheduled ${Formatters.peso(row.originalAmountDue ?? row.amountDue)}',
                        style: theme.textTheme.labelMedium,
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        'Paid ${Formatters.peso(row.amountPaid)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Remaining',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      Formatters.peso(row.balance),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (selectable && selected && amountController != null) ...[
            const SizedBox(height: AppSpacing.md),
            Padding(
              padding: const EdgeInsets.only(left: 52),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Amount to apply',
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                      TextButton(
                        onPressed: onUseFullAmount,
                        child: const Text('Full amount'),
                      ),
                    ],
                  ),
                  TextField(
                    key: ValueKey('installment-amount-${row.id}'),
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}$'),
                      ),
                    ],
                    onChanged: onAmountChanged,
                    decoration: InputDecoration(
                      prefixText: '₱ ',
                      hintText: '0.00',
                      helperText:
                          'Up to ${Formatters.peso(row.balance)} for this installment.',
                      helperMaxLines: 2,
                      errorText: _amountError(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
