import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/features/accounting/data/accounting_repository.dart';
import 'package:lending_app/shared/models/accounting.dart';

/// Create/edit bank account form. Balances move through journal
/// entries and reconciliation — never through this form.
class BankAccountFormDialog extends ConsumerStatefulWidget {
  const BankAccountFormDialog({super.key, this.account});

  final BankAccount? account;

  @override
  ConsumerState<BankAccountFormDialog> createState() =>
      _BankAccountFormDialogState();
}

class _BankAccountFormDialogState
    extends ConsumerState<BankAccountFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _bankName =
      TextEditingController(text: widget.account?.bankName ?? '');
  late final TextEditingController _accountName =
      TextEditingController(text: widget.account?.accountName ?? '');
  late final TextEditingController _accountNo =
      TextEditingController(text: widget.account?.accountNo ?? '');
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.account != null;

  @override
  void dispose() {
    _bankName.dispose();
    _accountName.dispose();
    _accountNo.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(accountingRepositoryProvider);
      final body = <String, dynamic>{
        'bank_name': _bankName.text.trim(),
        'account_name': _accountName.text.trim(),
        'account_no': _accountNo.text.trim(),
      };
      if (_isEdit) {
        await repo.updateBankAccount(widget.account!.id, body);
      } else {
        await repo.createBankAccount(body);
      }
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
      title: Text(_isEdit ? 'Edit bank account' : 'New bank account'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _bankName,
                decoration: const InputDecoration(
                  labelText: 'Bank',
                  hintText: 'e.g. BDO, BPI, GCash',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _accountName,
                decoration: const InputDecoration(
                  labelText: 'Account name',
                  hintText: 'e.g. LendCore Operations',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _accountNo,
                decoration: const InputDecoration(labelText: 'Account number'),
                keyboardType: TextInputType.number,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error),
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
          child: Text(_saving ? 'Saving…' : (_isEdit ? 'Save' : 'Create')),
        ),
      ],
    );
  }
}
