import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/formatters.dart';
import 'package:lending_app/core/utils/validators.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_cards.dart';
import 'package:lending_app/core/widgets/app_dialogs.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/core/widgets/app_pagination.dart';
import 'package:lending_app/core/widgets/app_states.dart';
import 'package:lending_app/features/accounting/application/accounting_providers.dart';
import 'package:lending_app/features/accounting/data/accounting_repository.dart';

/// JournalEntryPage — posted journal entries plus a "New entry" sheet
/// that debits one account and credits another.
class JournalEntryPage extends ConsumerWidget {
  const JournalEntryPage({super.key});

  Future<void> _newEntry(BuildContext context, WidgetRef ref) async {
    final posted = await AppBottomSheet.show<bool>(
      context,
      title: 'New journal entry',
      child: const _JournalEntrySheet(),
    );
    if (posted == true && context.mounted) {
      ref.invalidate(journalEntriesProvider);
      ref.invalidate(chartOfAccountsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Journal entry posted')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(journalQueryProvider);
    final entries = ref.watch(journalEntriesProvider);
    final scheme = Theme.of(context).colorScheme;

    return AppPageScaffold(
      title: 'Journal entries',
      maxWidth: 900,
      onRefresh: () async {
        ref.invalidate(journalEntriesProvider);
        await ref.read(journalEntriesProvider.future);
      },
      actions: [
        TextButton.icon(
          onPressed: () => _newEntry(context, ref),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('New entry'),
        ),
      ],
      child: entries.when(
        loading: () => const AppLoadingState(height: 300),
        error: (e, _) => AppErrorState(
          message: e.toString(),
          height: 300,
          onRetry: () => ref.invalidate(journalEntriesProvider),
        ),
        data: (page) => page.items.isEmpty
            ? const AppEmptyState(
                title: 'No journal entries yet',
                message: 'Post the first double-entry record.',
                icon: Icons.book_outlined,
                height: 300,
              )
            : Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Column(
                      children: [
                        for (final e in page.items)
                          AppTransactionTile(
                            title: e.description.isEmpty
                                ? e.entryNo
                                : e.description,
                            subtitle:
                                '${e.entryNo} · ${Formatters.date(e.date)} · ${e.debitAccount} → ${e.creditAccount}',
                            amount: e.amount,
                            status: e.status,
                          ),
                      ],
                    ),
                  ),
                  AppPagination(
                    page: page.page,
                    lastPage: page.lastPage,
                    total: page.total,
                    perPage: page.perPage,
                    onPageChanged: (p) => ref
                        .read(journalQueryProvider.notifier)
                        .state = query.copyWith(page: p),
                  ),
                ],
              ),
      ),
    );
  }
}

class _JournalEntrySheet extends ConsumerStatefulWidget {
  const _JournalEntrySheet();

  @override
  ConsumerState<_JournalEntrySheet> createState() =>
      _JournalEntrySheetState();
}

class _JournalEntrySheetState
    extends ConsumerState<_JournalEntrySheet> {
  static final _apiDate = DateFormat('yyyy-MM-dd');

  final _formKey = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _amount = TextEditingController();

  DateTime _date = DateTime.now();
  int? _debitAccountId;
  int? _creditAccountId;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(accountingRepositoryProvider).postJournalEntry({
        'date': _apiDate.format(_date),
        'description': _description.text.trim(),
        'debit_account_id': _debitAccountId,
        'credit_account_id': _creditAccountId,
        'amount': double.parse(_amount.text.replaceAll(',', '')),
      });
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(chartOfAccountsProvider);
    final options = accounts.value ?? const [];

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            Text(
              _error!,
              style:
                  TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (accounts.isLoading)
            const Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.md),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          AppDatePicker(
            label: 'Date',
            required: true,
            value: _date,
            lastDate: DateTime.now(),
            onChanged: (d) => setState(() => _date = d),
          ),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            label: 'Description',
            required: true,
            controller: _description,
            textCapitalization: TextCapitalization.sentences,
            validator: (v) => Validators.required(v, 'Description'),
          ),
          const SizedBox(height: AppSpacing.lg),
          AppDropdown<int>(
            label: 'Debit account',
            required: true,
            value: _debitAccountId,
            hint: 'Account to debit',
            items: [
              for (final a in options)
                DropdownMenuItem(
                  value: a.id,
                  child: Text('${a.code} · ${a.name}'),
                ),
            ],
            onChanged: (v) => setState(() => _debitAccountId = v),
            validator: (v) =>
                v == null ? 'Debit account is required' : null,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppDropdown<int>(
            label: 'Credit account',
            required: true,
            value: _creditAccountId,
            hint: 'Account to credit',
            items: [
              for (final a in options)
                DropdownMenuItem(
                  value: a.id,
                  child: Text('${a.code} · ${a.name}'),
                ),
            ],
            onChanged: (v) => setState(() => _creditAccountId = v),
            validator: (v) {
              if (v == null) return 'Credit account is required';
              if (v == _debitAccountId) {
                return 'Debit and credit accounts must differ';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            label: 'Amount',
            required: true,
            controller: _amount,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            prefixIcon: Icons.payments_outlined,
            validator: (v) => Validators.amount(v, min: 1),
          ),
          const SizedBox(height: AppSpacing.xxl),
          AppPrimaryButton(
            label: 'Post entry',
            icon: Icons.send_outlined,
            loading: _saving,
            expand: true,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}
