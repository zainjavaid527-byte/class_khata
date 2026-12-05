/// Login page — UI only, no business logic.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/error_banner.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../setup/presentation/providers/setup_providers.dart';
import '../providers/auth_providers.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final checkSetup = ref.read(checkSetupUseCaseProvider);
      final res = await checkSetup();
      if (res.isSuccess && res.valueOrThrow == false && mounted) {
        context.go('/setup');
      }
    });
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final useCase = ref.read(loginUseCaseProvider);
    final result = await useCase(
      email: _emailCtrl.text.trim(),
      password: _passwordCtrl.text,
    );

    if (!mounted) return;

    result.fold(
      onSuccess: (user) {
        ref.read(authSessionNotifierProvider.notifier).login(user);
        if (user.mustChangePassword) {
          context.go('/change-password');
        } else {
          context.go('/dashboard');
        }
      },
      onFailure: (f) {
        setState(() {
          _isLoading = false;
          _errorMessage = f.message;
        });
      },
    );
  }

  Future<void> _onFirstTimeUserPressed() async {
    final checkSetup = ref.read(checkSetupUseCaseProvider);
    final res = await checkSetup();
    final isComplete = res.isSuccess && res.valueOrThrow;

    if (!isComplete) {
      if (mounted) context.go('/setup');
      return;
    }

    if (!mounted) return;
    final shouldReset = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Start Fresh Setup?'),
        content: const Text(
          'An academy account is already configured on this system.\n\n'
          'To create a new account, the existing data needs to be cleared so you can run the First-Time Setup Wizard.\n\n'
          'Do you want to reset and create a new account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset & Create Account'),
          ),
        ],
      ),
    );

    if ((shouldReset ?? false) && mounted) {
      setState(() => _isLoading = true);
      final resetResult = await ref.read(resetDatabaseUseCaseProvider).call();
      if (!mounted) return;
      setState(() => _isLoading = false);

      resetResult.fold(
        onSuccess: (_) {
          context.go('/setup');
        },
        onFailure: (f) {
          setState(() => _errorMessage = f.message);
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Logo / Title
                    Text(
                      'ClassKhata',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: isDark ? AppColors.darkTextPrimary : AppColors.heading,
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Sign in to continue',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: isDark ? AppColors.darkTextSecondary : AppColors.textMuted,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),

                    if (_errorMessage != null) ...[
                      ErrorBanner(message: _errorMessage!),
                      const SizedBox(height: 16),
                    ],

                    AppTextField(
                      controller: _emailCtrl,
                      label: 'Email',
                      keyboardType: TextInputType.emailAddress,
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Email is required.' : null,
                    ),
                    const SizedBox(height: 16),

                    AppTextField(
                      controller: _passwordCtrl,
                      label: 'Password',
                      obscureText: _obscurePassword,
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword ? Icons.visibility_off : Icons.visibility,
                          size: 18,
                        ),
                        onPressed: () =>
                            setState(() => _obscurePassword = !_obscurePassword),
                      ),
                      validator: (v) =>
                          (v == null || v.isEmpty) ? 'Password is required.' : null,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 24),

                    PrimaryButton(
                      label: 'Sign In',
                      onPressed: _isLoading ? null : _submit,
                      isLoading: _isLoading,
                    ),
                    const SizedBox(height: 12),

                    TextButton.icon(
                      icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
                      label: const Text('First time user? Create Admin Account'),
                      onPressed: _isLoading ? null : _onFirstTimeUserPressed,
                    ),
                    const SizedBox(height: 4),

                    TextButton(
                      onPressed: () => context.go('/recover-password'),
                      child: const Text('Forgot Password?'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
