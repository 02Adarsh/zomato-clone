import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import '../../state/auth_provider.dart';

/// Email OTP password reset: request a code, then choose a new password.
class PasswordResetScreen extends StatefulWidget {
  const PasswordResetScreen({super.key});

  @override
  State<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<PasswordResetScreen> {
  final _emailKey = GlobalKey<FormState>();
  final _resetKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  int _step = 0;
  bool _busy = false;
  String? _sentTo;

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (!_emailKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    setState(() => _busy = true);
    final ok = await auth.requestPasswordReset(_emailController.text.trim());
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      AppSnack.show(context, auth.error ?? 'Could not request a reset code',
          error: true);
      return;
    }
    setState(() {
      _step = 1;
      _sentTo = _emailController.text.trim();
    });
    final debug = auth.lastPasswordResetDebugOtp;
    if (debug != null && debug.isNotEmpty) {
      _codeController.text = debug;
      AppSnack.show(context, 'Dev mode: reset code auto-filled ($debug)');
    }
  }

  Future<void> _resetPassword() async {
    if (!_resetKey.currentState!.validate()) return;
    if (_passwordController.text != _confirmController.text) {
      AppSnack.show(context, 'Passwords do not match', error: true);
      return;
    }
    final auth = context.read<AuthProvider>();
    setState(() => _busy = true);
    final ok = await auth.resetPassword(
      email: _sentTo ?? _emailController.text.trim(),
      code: _codeController.text.trim(),
      newPassword: _passwordController.text,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      AppSnack.show(context, auth.error ?? 'Could not reset password',
          error: true);
      return;
    }
    AppSnack.show(context, 'Password updated. You can now log in.');
    context.go('/email-login');
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('Reset password'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          child: _step == 0 ? _requestForm(auth) : _resetForm(auth),
        ),
      ),
    );
  }

  Widget _requestForm(AuthProvider auth) {
    return Form(
      key: _emailKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Forgot your password?',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          const Text(
            'Enter your account email. If it exists, we will send a 6-digit reset code.',
            style: TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            validator: (value) {
              final email = (value ?? '').trim();
              if (email.isEmpty) return 'Enter your email';
              if (!RegExp(r'^[\w.\-+]+@[\w.\-]+\.[A-Za-z]{2,}$')
                  .hasMatch(email)) {
                return 'That email does not look right';
              }
              return null;
            },
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.alternate_email, size: 19),
            ),
          ),
          const SizedBox(height: 20),
          AppButton(
            label: 'Send reset code',
            loading: _busy || auth.loading,
            onPressed: _requestCode,
          ),
        ],
      ),
    );
  }

  Widget _resetForm(AuthProvider auth) {
    return Form(
      key: _resetKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Enter the code sent to $_sentTo',
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 20),
          TextFormField(
            controller: _codeController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            validator: (value) => (value ?? '').trim().length == 6
                ? null
                : 'Enter the 6-digit code',
            decoration: const InputDecoration(
              labelText: 'Reset code',
              counterText: '',
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _passwordController,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            validator: (value) {
              final password = value ?? '';
              if (password.length < 6) return 'Use at least 6 characters';
              return null;
            },
            decoration: const InputDecoration(labelText: 'New password'),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _confirmController,
            obscureText: true,
            validator: (value) => value != _passwordController.text
                ? 'Passwords do not match'
                : null,
            decoration:
                const InputDecoration(labelText: 'Confirm new password'),
          ),
          const SizedBox(height: 20),
          AppButton(
            label: 'Update password',
            loading: _busy || auth.loading,
            onPressed: _resetPassword,
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() => _step = 0),
            child: const Text('Use a different email'),
          ),
        ],
      ),
    );
  }
}
