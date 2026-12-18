import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_fields.dart';
import '../../../core/widgets/app_page_scaffold.dart';
import '../../auth/application/auth_controller.dart';
import '../../settings/data/settings_repository.dart';
import '../application/borrower_providers.dart';
import '../data/borrower_repository.dart';

final _borrowerBranchesProvider = FutureProvider.autoDispose((ref) {
  return ref.watch(settingsRepositoryProvider).branches();
});

/// BorrowerCreatePage / BorrowerEditPage — one validated form.
/// Duplicate-submit prevention + unsaved-change guard per spec.
class BorrowerFormPage extends ConsumerStatefulWidget {
  const BorrowerFormPage({super.key, this.borrowerId});

  /// null → create; non-null → edit existing.
  final int? borrowerId;

  @override
  ConsumerState<BorrowerFormPage> createState() => _BorrowerFormPageState();
}

class _BorrowerFormPageState extends ConsumerState<BorrowerFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _middle = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _notes = TextEditingController();

  bool _loading = false;
  bool _saving = false;
  bool _dirty = false;
  String? _error;
  int? _branchId;
  bool _branchInitialized = false;

  bool get _isEdit => widget.borrowerId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) _load();
    for (final c in [_first, _last, _middle, _phone, _email, _address, _notes]) {
      c.addListener(() => _dirty = true);
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final b = await ref
          .read(borrowerRepositoryProvider)
          .detail(widget.borrowerId!);
      _first.text = b.firstName;
      _last.text = b.lastName;
      _middle.text = b.middleName ?? '';
      _phone.text = b.phone ?? '';
      _email.text = b.email ?? '';
      _address.text = b.address ?? '';
      _notes.text = b.notes ?? '';
      _branchId = b.branchId;
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    for (final c in [_first, _last, _middle, _phone, _email, _address, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = {
      'first_name': _first.text.trim(),
      'last_name': _last.text.trim(),
      'middle_name': _middle.text.trim(),
      'phone': _phone.text.trim(),
      'email': _email.text.trim(),
      'address': _address.text.trim(),
      'notes': _notes.text.trim(),
      'branch_id': _branchId,
    };
    try {
      final repo = ref.read(borrowerRepositoryProvider);
      final borrower = _isEdit
          ? await repo.update(widget.borrowerId!, body)
          : await repo.create(body);
      _dirty = false;
      ref.invalidate(borrowerListProvider);
      ref.invalidate(borrowerDetailProvider(borrower.id));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEdit ? 'Borrower updated' : 'Borrower created',
            ),
          ),
        );
        context.go(Routes.borrowerDetail(borrower.id));
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _branchSelector(BuildContext context) {
    final branches = ref.watch(_borrowerBranchesProvider).valueOrNull ?? const [];
    final user = ref.watch(authControllerProvider).user;
    final restrictedBranchId = user != null && !user.isAdmin ? user.branchId : null;
    if (!_branchInitialized) {
      _branchId ??= restrictedBranchId;
      _branchInitialized = true;
    }

    if (restrictedBranchId != null) {
      final branchName = branches
          .where((branch) => branch.id == restrictedBranchId)
          .map((branch) => branch.name)
          .firstOrNull;
      return InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Branch',
          helperText: 'Borrowers you create stay assigned to your branch.',
        ),
        child: Text(branchName ?? 'Assigned branch'),
      );
    }

    if (branches.isEmpty) return const SizedBox.shrink();
    return DropdownButtonFormField<int?>(
      initialValue: _branchId,
      decoration: const InputDecoration(
        labelText: 'Branch',
        helperText: 'Organization-wide borrowers are not visible to branch-restricted users.',
      ),
      items: [
        const DropdownMenuItem<int?>(
          value: null,
          child: Text('Organization-wide'),
        ),
        for (final branch in branches)
          DropdownMenuItem<int?>(
            value: branch.id,
            child: Text(branch.name),
          ),
      ],
      onChanged: (value) {
        _dirty = true;
        setState(() => _branchId = value);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !_dirty) return;
        final discard = await UnsavedChangesGuard.confirmDiscard(context);
        if (discard && context.mounted) context.pop();
      },
      child: AppPageScaffold(
        title: _isEdit ? 'Edit borrower' : 'New borrower',
        maxWidth: AppDimensions.formMaxWidth,
        child: Form(
          key: _formKey,
          onChanged: () => _dirty = true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_loading)
                const LinearProgressIndicator(minHeight: 2),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              AppTextField(
                label: 'First name',
                required: true,
                controller: _first,
                textCapitalization: TextCapitalization.words,
                validator: (v) => Validators.required(v, 'First name'),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Middle name',
                controller: _middle,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Last name',
                required: true,
                controller: _last,
                textCapitalization: TextCapitalization.words,
                validator: (v) => Validators.required(v, 'Last name'),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Mobile number',
                required: true,
                controller: _phone,
                keyboardType: TextInputType.phone,
                prefixIcon: Icons.phone_outlined,
                validator: Validators.phone,
              ),
              const SizedBox(height: AppSpacing.lg),
              _branchSelector(context),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Email',
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                prefixIcon: Icons.mail_outline,
                validator: (v) =>
                    v == null || v.isEmpty ? null : Validators.email(v),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Address',
                controller: _address,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Notes',
                controller: _notes,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: AppSpacing.xxl),
              AppPrimaryButton(
                label: _isEdit ? 'Save changes' : 'Create borrower',
                icon: _isEdit ? Icons.save_outlined : Icons.person_add_outlined,
                loading: _saving,
                expand: true,
                onPressed: _saving ? null : _save,
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }
}
