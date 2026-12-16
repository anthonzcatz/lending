import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/widgets/app_badges.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/loans/application/loan_providers.dart';
import 'package:lending_app/features/loans/data/loan_repository.dart';
import 'package:lending_app/shared/models/loan.dart';

/// Write-off confirmation dialog — requires a reason, warns about
/// the accounting + blacklist consequences before committing.
Future<void> confirmWriteOff(BuildContext context, WidgetRef ref, Loan loan) async {
  final reasonController = TextEditingController();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Write off loan?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'This moves the outstanding principal of ${loan.loanNo} '
            '(${Formatters.peso(loan.outstandingPrincipal)}) to bad debt '
            'expense and blacklists the borrower. The debt remains '
            'collectible — payments can still be recorded as recoveries.',
          ),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            controller: reasonController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Reason',
              hintText: 'e.g. Borrower unreachable for 4 months',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Write off'),
        ),
      ],
    ),
  );

  if (confirmed != true) return;
  final reason = reasonController.text.trim();
  if (reason.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('A reason is required to write off a loan.')),
      );
    }
    return;
  }

  try {
    await ref.read(loanRepositoryProvider).writeOff(loan.id, reason: reason);
    ref.invalidate(loanDetailProvider(loan.id));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Loan ${loan.loanNo} written off.')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }
}

/// Log promise-to-pay dialog — date picker, optional amount and note.
Future<void> logPromise(BuildContext context, WidgetRef ref, Loan loan) async {
  DateTime promisedDate = DateTime.now().add(const Duration(days: 7));
  final amountController = TextEditingController();
  final noteController = TextEditingController();

  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        title: const Text('Log promise to pay'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(Formatters.date(promisedDate)),
              subtitle: const Text('Promised date'),
              onTap: () async {
                final picked = await showDatePicker(
                  context: dialogContext,
                  initialDate: promisedDate,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (picked != null) {
                  setState(() => promisedDate = picked);
                }
              },
            ),
            TextField(
              controller: amountController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Amount (optional)',
                prefixText: '₱ ',
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: noteController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save promise'),
          ),
        ],
      ),
    ),
  );

  if (saved != true) return;
  try {
    await ref.read(loanRepositoryProvider).createPromise(
          loan.id,
          promisedDate: promisedDate,
          amount: double.tryParse(amountController.text.trim()),
          note: noteController.text.trim(),
        );
    ref.invalidate(loanPromisesProvider(loan.id));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Promise to pay logged.')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }
}

/// Promise-to-pay history section for the loan detail page.
class PromisesSection extends ConsumerWidget {
  const PromisesSection({super.key, required this.loan});

  final Loan loan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final promises = ref.watch(loanPromisesProvider(loan.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: 'Promises to pay',
          actionLabel: 'Log promise',
          onAction: (loan.status == 'active' || loan.status == 'overdue')
              ? () => logPromise(context, ref, loan)
              : null,
        ),
        promises.when(
          loading: () => const AppLoadingState(height: 100),
          error: (e, _) => const AppEmptyState(
            title: 'Could not load promises',
            height: 100,
          ),
          data: (rows) {
            if (rows.isEmpty) {
              return const AppEmptyState(
                title: 'No promises logged',
                icon: Icons.handshake_outlined,
                height: 120,
              );
            }
            return Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    ListTile(
                      leading: Icon(
                        rows[i].status == 'kept'
                            ? Icons.check_circle_outline
                            : rows[i].status == 'broken'
                                ? Icons.cancel_outlined
                                : Icons.schedule,
                        color: rows[i].status == 'kept'
                            ? Colors.green
                            : rows[i].status == 'broken'
                                ? scheme.error
                                : scheme.outline,
                      ),
                      title: Text(
                        Formatters.date(rows[i].promisedDate) +
                            (rows[i].amount != null
                                ? ' · ${Formatters.peso(rows[i].amount!)}'
                                : ''),
                        style: theme.textTheme.bodyMedium,
                      ),
                      subtitle: rows[i].note.isNotEmpty
                          ? Text(rows[i].note,
                              maxLines: 2, overflow: TextOverflow.ellipsis)
                          : null,
                      trailing: AppStatusBadge(status: rows[i].status),
                    ),
                    if (i < rows.length - 1) const Divider(height: 1),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
