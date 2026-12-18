import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:lending_app/core/network/api_exception.dart';
import 'package:lending_app/core/providers/app_providers.dart';
import 'package:lending_app/core/router/routes.dart';
import 'package:lending_app/core/theme/app_dimensions.dart';
import 'package:lending_app/core/theme/app_spacing.dart';
import 'package:lending_app/core/utils/validators.dart';
import 'package:lending_app/core/widgets/app_buttons.dart';
import 'package:lending_app/core/widgets/app_fields.dart';
import 'package:lending_app/core/widgets/app_page_scaffold.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';

/// SecuritySettingsPage — change password form (POST /auth/password),
/// active-session note and a sign-out action.
class SecuritySettingsPage extends ConsumerStatefulWidget {
  const SecuritySettingsPage({super.key});

  @override
  ConsumerState<SecuritySettingsPage> createState() =>
      _SecuritySettingsPageState();
}

class _SecuritySettingsPageState extends ConsumerState<SecuritySettingsPage> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _newPassword.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(apiClientProvider)
          .post(
            '/auth/password',
            body: {
              'current_password': _current.text,
              'password': _newPassword.text,
              'password_confirmation': _confirm.text,
            },
          );
      _current.clear();
      _newPassword.clear();
      _confirm.clear();
      // Refresh the session user — a cleared must-change flag releases
      // the router guard that locked navigation to this page.
      await ref.read(authControllerProvider.notifier).restore();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Password updated')));
        if (ref.read(authControllerProvider).user?.mustChangePassword ==
            false) {
          context.go(Routes.home);
        }
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _signOut() async {
    await ref.read(authControllerProvider.notifier).logout();
    if (mounted) context.go(Routes.login);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final forced =
        ref.watch(authControllerProvider).user?.mustChangePassword ?? false;

    return AppPageScaffold(
      title: 'Security',
      maxWidth: AppDimensions.formMaxWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (forced) ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: scheme.errorContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.error.withValues(alpha: 0.4)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_outlined, size: 20, color: scheme.error),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'For your security, set a new password before '
                      'continuing. You are using a temporary password.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
          Text('Change password', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.lg),
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTextField(
                  label: 'Current password',
                  required: true,
                  controller: _current,
                  obscureText: true,
                  prefixIcon: Icons.lock_outline,
                  validator: Validators.loginPassword,
                ),
                const SizedBox(height: AppSpacing.lg),
                AppTextField(
                  label: 'New password',
                  required: true,
                  controller: _newPassword,
                  obscureText: true,
                  prefixIcon: Icons.lock_reset_outlined,
                  validator: Validators.password,
                ),
                const SizedBox(height: AppSpacing.lg),
                AppTextField(
                  label: 'Confirm new password',
                  required: true,
                  controller: _confirm,
                  obscureText: true,
                  prefixIcon: Icons.lock_reset_outlined,
                  validator: (v) {
                    final base = Validators.password(v);
                    if (base != null) return base;
                    if (v != _newPassword.text) {
                      return 'Passwords do not match';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.xxl),
                AppPrimaryButton(
                  label: 'Update password',
                  icon: Icons.key_outlined,
                  loading: _saving,
                  expand: true,
                  onPressed: _saving ? null : _changePassword,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
          Text('Active sessions', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.lg),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.devices_outlined,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'Your account is signed in on this device. Sessions '
                    'expire automatically based on server policy and are '
                    'revoked immediately when your account is disabled or '
                    'your password is reset.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
          AppSecondaryButton(
            label: 'Sign out',
            icon: Icons.logout_outlined,
            expand: true,
            onPressed: _signOut,
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }
}
