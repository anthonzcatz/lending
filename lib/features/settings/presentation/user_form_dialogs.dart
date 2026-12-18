import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lending_app/core/providers/app_providers.dart';
import 'package:lending_app/core/utils/validators.dart';

import 'package:lending_app/core/theme/app_colors.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/features/settings/data/settings_repository.dart';
import 'package:lending_app/shared/models/user.dart';

final _branchesProvider = FutureProvider.autoDispose((ref) {
  ref.watch(syncRevisionProvider);
  return ref.watch(settingsRepositoryProvider).branches();
});

/// Create/edit user form. In create mode all fields are required;
/// in edit mode the password field is absent (use Reset password).
class UserFormDialog extends ConsumerStatefulWidget {
  const UserFormDialog({super.key, this.user});

  final AppUser? user;

  @override
  ConsumerState<UserFormDialog> createState() => _UserFormDialogState();
}

class _UserFormDialogState extends ConsumerState<UserFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.user?.name ?? '',
  );
  late final TextEditingController _email = TextEditingController(
    text: widget.user?.email ?? '',
  );
  final _password = TextEditingController();
  late String _role = widget.user?.role ?? 'collector';
  int? _branchId;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.user != null;

  @override
  void initState() {
    super.initState();
    _branchId = widget.user?.branchId;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(settingsRepositoryProvider);
      if (_isEdit) {
        await repo.updateUser(widget.user!.id, {
          'name': _name.text.trim(),
          'email': _email.text.trim(),
          'role': _role,
          'branch_id': _branchId,
        });
      } else {
        await repo.createUser({
          'name': _name.text.trim(),
          'email': _email.text.trim(),
          'password': _password.text,
          'role': _role,
          'branch_id': _branchId,
        });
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
    final branches = ref.watch(_branchesProvider).valueOrNull ?? const [];

    return AlertDialog(
      title: Text(_isEdit ? 'Edit user' : 'New user'),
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
                  decoration: const InputDecoration(labelText: 'Email'),
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Required';
                    if (!v.contains('@')) return 'Invalid email';
                    return null;
                  },
                ),
                if (!_isEdit) ...[
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _password,
                    decoration: const InputDecoration(
                      labelText: 'Temporary password',
                      helperText:
                          'At least 8 characters with letters and numbers',
                    ),
                    obscureText: true,
                    validator: Validators.password,
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: const [
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                    DropdownMenuItem(value: 'manager', child: Text('Manager')),
                    DropdownMenuItem(
                      value: 'collector',
                      child: Text('Collector'),
                    ),
                    DropdownMenuItem(value: 'staff', child: Text('Staff')),
                  ],
                  onChanged: (v) => setState(() => _role = v ?? 'collector'),
                ),
                if (branches.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<int?>(
                    initialValue: _branchId,
                    decoration: const InputDecoration(
                      labelText: 'Branch (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('No branch'),
                      ),
                      for (final b in branches)
                        DropdownMenuItem<int?>(
                          value: b.id,
                          child: Text(b.name),
                        ),
                    ],
                    onChanged: (v) => setState(() => _branchId = v),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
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

/// Per-user action sheet: edit, reset password, disable/enable.
class UserActionsSheet extends ConsumerStatefulWidget {
  const UserActionsSheet({super.key, required this.user});

  final AppUser user;

  @override
  ConsumerState<UserActionsSheet> createState() => _UserActionsSheetState();
}

class _UserActionsSheetState extends ConsumerState<UserActionsSheet> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final user = widget.user;

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.name, style: theme.textTheme.titleMedium),
                Text(user.email, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit details'),
            enabled: !_busy,
            onTap: () async {
              final navigator = Navigator.of(context);
              final changed = await showDialog<bool>(
                context: context,
                builder: (_) => UserFormDialog(user: user),
              );
              if (!mounted) return;
              if (changed == true) {
                navigator.pop(true);
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.lock_reset_outlined),
            title: const Text('Reset password'),
            subtitle: const Text('They will be signed out everywhere'),
            enabled: !_busy,
            onTap: () async {
              final password = await showDialog<String>(
                context: context,
                builder: (_) => const _ResetPasswordDialog(),
              );
              if (password == null || password.isEmpty) return;
              await _run(
                () => ref
                    .read(settingsRepositoryProvider)
                    .resetUserPassword(user.id, password),
              );
            },
          ),
          ListTile(
            leading: Icon(
              user.disabled ? Icons.check_circle_outline : Icons.block_outlined,
              color: user.disabled ? AppColors.success : scheme.error,
            ),
            title: Text(
              user.disabled ? 'Re-enable account' : 'Disable account',
            ),
            subtitle: Text(
              user.disabled
                  ? 'Restore sign-in access'
                  : 'Sign-in blocked, sessions revoked',
            ),
            enabled: !_busy,
            onTap: () => _run(
              () => ref
                  .read(settingsRepositoryProvider)
                  .setUserDisabled(user.id, !user.disabled),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      ),
    );
  }
}

class _ResetPasswordDialog extends StatefulWidget {
  const _ResetPasswordDialog();

  @override
  State<_ResetPasswordDialog> createState() => _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends State<_ResetPasswordDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reset password'),
      content: SizedBox(
        width: 320,
        child: TextField(
          controller: _controller,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'New password',
            helperText: 'At least 8 characters with letters and numbers',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (Validators.password(_controller.text) == null) {
              Navigator.of(context).pop(_controller.text);
            }
          },
          child: const Text('Reset'),
        ),
      ],
    );
  }
}
