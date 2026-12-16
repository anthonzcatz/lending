import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/features/investors/data/investor_repository.dart';
import 'package:lending_app/shared/models/investor.dart';

/// Create/edit investor form. Capital is added separately through
/// contribution transactions — this form manages identity only.
class InvestorFormDialog extends ConsumerStatefulWidget {
  const InvestorFormDialog({super.key, this.investor});

  final Investor? investor;

  @override
  ConsumerState<InvestorFormDialog> createState() =>
      _InvestorFormDialogState();
}

class _InvestorFormDialogState extends ConsumerState<InvestorFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.investor?.name ?? '');
  late final TextEditingController _email =
      TextEditingController(text: widget.investor?.email ?? '');
  late final TextEditingController _phone =
      TextEditingController(text: widget.investor?.phone ?? '');
  late String _status = widget.investor?.status ?? 'active';
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.investor != null;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(investorRepositoryProvider);
      final body = <String, dynamic>{
        'name': _name.text.trim(),
        'email': _email.text.trim().isEmpty ? null : _email.text.trim(),
        'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
      };
      if (_isEdit) {
        body['status'] = _status;
        await repo.updateInvestor(widget.investor!.id, body);
      } else {
        await repo.createInvestor(body);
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
      title: Text(_isEdit ? 'Edit investor' : 'New investor'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _email,
                  decoration:
                      const InputDecoration(labelText: 'Email (optional)'),
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) {
                    if (v != null && v.isNotEmpty && !v.contains('@')) {
                      return 'Invalid email';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _phone,
                  decoration:
                      const InputDecoration(labelText: 'Phone (optional)'),
                  keyboardType: TextInputType.phone,
                ),
                if (_isEdit) ...[
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: const [
                      DropdownMenuItem(
                          value: 'active', child: Text('Active')),
                      DropdownMenuItem(
                          value: 'inactive', child: Text('Inactive')),
                    ],
                    onChanged: (v) => setState(() => _status = v ?? 'active'),
                  ),
                ],
                if (!_isEdit) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Capital is added afterwards through a contribution '
                    'transaction on the investor page.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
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
