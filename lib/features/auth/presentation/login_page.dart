import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_fields.dart';
import '../../../core/widgets/app_motion.dart';
import '../../../core/utils/validators.dart';
import '../application/auth_controller.dart';

/// LoginPage — the front door. Wide layouts get a split view: brand
/// panel on the left, form on the right. Compact layouts get the
/// gradient brand header above the form card.
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .login(email: _email.text.trim(), password: _password.text);
      if (mounted) context.go(Routes.home);
    } on ApiException catch (e) {
      setState(() => _error = e.isUnauthorized
          ? 'Invalid email or password.'
          : e.message);
    } catch (_) {
      setState(() => _error = 'Unable to sign in. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;

    return Scaffold(
      body: wide
          ? Row(
              children: [
                const Expanded(flex: 5, child: _BrandPanel()),
                Expanded(
                  flex: 4,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.xxxl),
                      child: _FormCard(
                        formKey: _formKey,
                        email: _email,
                        password: _password,
                        loading: _loading,
                        obscure: _obscure,
                        error: _error,
                        onToggleObscure: () =>
                            setState(() => _obscure = !_obscure),
                        onSubmit: _submit,
                      ),
                    ),
                  ),
                ),
              ],
            )
          : SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.xxl),
                  child: Column(
                    children: [
                      const _CompactBrandHeader(),
                      const SizedBox(height: AppSpacing.xxl),
                      _FormCard(
                        formKey: _formKey,
                        email: _email,
                        password: _password,
                        loading: _loading,
                        obscure: _obscure,
                        error: _error,
                        onToggleObscure: () =>
                            setState(() => _obscure = !_obscure),
                        onSubmit: _submit,
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// Full-height gradient brand panel for wide layouts.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary,
            Color.alphaBlend(Colors.black.withValues(alpha: 0.25), scheme.primary),
          ],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.massive),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _BrandMark(size: 52, onDark: true),
              const Spacer(),
              FadeInSlide(
                delay: const Duration(milliseconds: 100),
                child: Text(
                  'Lending operations,\nbeautifully simple.',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                        letterSpacing: -0.5,
                      ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              FadeInSlide(
                delay: const Duration(milliseconds: 200),
                child: Text(
                  'Loans, collections, investors and accounting —\none workspace for your whole lending business.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.75),
                        height: 1.5,
                      ),
                ),
              ),
              const Spacer(),
              FadeInSlide(
                delay: const Duration(milliseconds: 300),
                child: Row(
                  children: [
                    for (final (icon, label) in [
                      (Icons.shield_outlined, 'Secure'),
                      (Icons.bolt_outlined, 'Fast'),
                      (Icons.insights_outlined, 'Insightful'),
                    ]) ...[
                      Icon(icon, size: 14, color: Colors.white.withValues(alpha: 0.6)),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.6),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xl),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact brand header for narrow layouts.
class _CompactBrandHeader extends StatelessWidget {
  const _CompactBrandHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FadeInSlide(
      child: Column(
        children: [
          const _BrandMark(size: 56, onDark: false),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Welcome back',
            style: theme.textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Sign in to your lending workspace',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.size, required this.onDark});

  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: onDark
              ? [Colors.white.withValues(alpha: 0.22), Colors.white.withValues(alpha: 0.08)]
              : [scheme.primary, scheme.primary.withValues(alpha: 0.8)],
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: onDark
            ? Border.all(color: Colors.white.withValues(alpha: 0.25))
            : null,
        boxShadow: AppShadows.raised,
      ),
      child: Icon(
        Icons.account_balance,
        color: Colors.white,
        size: size * 0.5,
      ),
    );
  }
}

class _FormCard extends StatelessWidget {
  const _FormCard({
    required this.formKey,
    required this.email,
    required this.password,
    required this.loading,
    required this.obscure,
    required this.error,
    required this.onToggleObscure,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController email;
  final TextEditingController password;
  final bool loading;
  final bool obscure;
  final String? error;
  final VoidCallback onToggleObscure;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return FadeInSlide(
      delay: const Duration(milliseconds: 150),
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: AppDimensions.formMaxWidth),
        child: Container(
          padding: EdgeInsets.all(wide ? AppSpacing.xxxl : AppSpacing.xxl),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: scheme.outlineVariant),
            boxShadow: AppShadows.raised,
          ),
          child: Form(
            key: formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide) ...[
                  Text('Sign in', style: theme.textTheme.headlineSmall),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Enter your workspace credentials',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                ],
                if (error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline,
                            size: 18, color: scheme.error),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            error!,
                            style: TextStyle(
                              fontSize: 13,
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
                AppTextField(
                  label: 'Email',
                  required: true,
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  prefixIcon: Icons.mail_outline,
                  validator: Validators.email,
                ),
                const SizedBox(height: AppSpacing.lg),
                AppTextField(
                  label: 'Password',
                  required: true,
                  controller: password,
                  obscureText: obscure,
                  prefixIcon: Icons.lock_outline,
                  validator: Validators.loginPassword,
                  suffix: IconButton(
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                    ),
                    onPressed: onToggleObscure,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),
                AppPrimaryButton(
                  label: 'Sign in',
                  loading: loading,
                  expand: true,
                  onPressed: onSubmit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
