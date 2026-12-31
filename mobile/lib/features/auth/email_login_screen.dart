import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../state/auth_provider.dart';

/// Email OTP login: email → 6-digit code → signed in.
/// Legacy local development may additionally ask for a phone number; release
/// email-only builds never require one.
class EmailLoginScreen extends StatefulWidget {
  const EmailLoginScreen({super.key});

  @override
  State<EmailLoginScreen> createState() => _EmailLoginScreenState();
}

class _EmailLoginScreenState extends State<EmailLoginScreen> {
  final bool _emailOnly = AppConfig.emailOnlyAuth;
  final _emailFormKey = GlobalKey<FormState>();
  final _codeFormKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();
  final _codeFocus = FocusNode();

  int _step = 0; // 0 = email, 1 = code, 2 = phone
  bool _passwordMode = false;
  bool _busy = false;
  Timer? _timer;
  int _secondsLeft = 30;
  String? _sentTo;

  @override
  void initState() {
    super.initState();
    final pending = context.read<AuthProvider>().pendingEmail;
    if (pending != null && pending.isNotEmpty) _emailController.text = pending;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_secondsLeft <= 1) {
        t.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  Future<void> _sendCode() async {
    if (!_emailFormKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    setState(() => _busy = true);
    final ok = await auth.requestEmailOtp(_emailController.text.trim());
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _step = 1;
        _sentTo = auth.pendingEmail;
      }
    });
    if (!ok) {
      AppSnack.show(context, auth.error ?? 'Could not send the code',
          error: true);
      return;
    }
    _startTimer();
    final debug = auth.lastEmailDebugOtp;
    if (debug != null && debug.isNotEmpty) {
      _codeController.text = debug;
      AppSnack.show(context, 'Dev mode: code auto-filled ($debug)');
    }
    _codeFocus.requestFocus();
  }

  Future<void> _verifyCode() async {
    if (!_codeFormKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    setState(() => _busy = true);
    final result = await auth.verifyEmailOtp(
      email: _sentTo ?? _emailController.text.trim(),
      code: _codeController.text.trim(),
      phone: !_emailOnly && _step == 2 ? _phoneController.text.trim() : null,
      password:
          !auth.pendingEmailExistingUser ? _passwordController.text : null,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case 'ok':
        AppSnack.show(context, 'Signed in as ${auth.user?.name ?? 'you'}');
        context.go(auth.user?.role == 'restaurant' ? '/partner' : '/home');
        break;
      case 'needs_phone':
        if (_emailOnly) {
          AppSnack.show(context, auth.error ?? 'Could not create the account',
              error: true);
        } else {
          setState(() => _step = 2);
          AppSnack.show(context,
              'Please add a mobile number — your account is created with it');
        }
        break;
      default:
        AppSnack.show(context, auth.error ?? 'Wrong or expired code',
            error: true);
    }
  }

  Future<void> _passwordLogin() async {
    if (!_passwordFormKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    setState(() => _busy = true);
    final ok = await auth.loginWithEmailPassword(
      email: _emailController.text.trim(),
      password: _passwordController.text,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      context.go(auth.user?.role == 'restaurant' ? '/partner' : '/home');
    } else {
      AppSnack.show(context, auth.error ?? 'Invalid email or password',
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: !_emailOnly,
        leading: _emailOnly
            ? const SizedBox.shrink()
            : IconButton(
                onPressed: () => context.pop(),
                icon:
                    const Icon(Icons.arrow_back, color: AppColors.textPrimary),
              ),
        title: const Text('Login with email'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () {
                    setState(() {
                      _passwordMode = !_passwordMode;
                      _step = 0;
                      _timer?.cancel();
                    });
                    auth.clearError();
                  },
                  child: Text(
                      _passwordMode ? 'Use email OTP' : 'Use password login'),
                ),
              ),
              Text(
                _passwordMode ? 'Welcome back' : 'Continue with email',
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              Text(
                _passwordMode
                    ? 'Log in with your email and password, or reset your password.'
                    : _step == 0
                        ? 'We will email you a 6-digit verification code.'
                        : _step == 1 || _emailOnly
                            ? 'Enter the 6-digit code we sent to $_sentTo'
                            : 'Add your mobile number to finish creating the account.',
                style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                    height: 1.4),
              ),
              const SizedBox(height: 24),
              if (_passwordMode)
                _passwordStep(auth)
              else if (_step == 0)
                _emailStep(auth)
              else if (_step == 1 || _emailOnly)
                _codeStep(auth)
              else
                _phoneStep(auth),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emailStep(AuthProvider auth) {
    return Form(
      key: _emailFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            validator: (v) {
              final value = (v ?? '').trim();
              if (value.isEmpty) return 'Enter your email';
              if (!RegExp(r'^[\w.\-+]+@[\w.\-]+\.[A-Za-z]{2,}$')
                  .hasMatch(value)) {
                return 'That email does not look right';
              }
              return null;
            },
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            decoration: const InputDecoration(
              hintText: 'you@gmail.com',
              prefixIcon: Icon(Icons.alternate_email, size: 18),
            ),
          ),
          const SizedBox(height: 18),
          AppButton(
              label: 'Send code',
              loading: _busy || auth.loading,
              onPressed: _sendCode),
        ],
      ),
    );
  }

  Widget _codeStep(AuthProvider auth) {
    return Form(
      key: _codeFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextFormField(
            controller: _codeController,
            focusNode: _codeFocus,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            validator: (v) =>
                (v ?? '').trim().length == 6 ? null : 'Enter the 6-digit code',
            style: const TextStyle(
                fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 12),
            textAlign: TextAlign.center,
            decoration:
                const InputDecoration(hintText: '••••••', counterText: ''),
          ),
          if (!auth.pendingEmailExistingUser) ...[
            const SizedBox(height: 16),
            TextFormField(
              controller: _passwordController,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              validator: (value) {
                final password = value ?? '';
                if (password.isNotEmpty && password.length < 6) {
                  return 'Password must be at least 6 characters';
                }
                return null;
              },
              decoration: const InputDecoration(
                labelText: 'Create a password (optional)',
                helperText: 'Use it next time instead of the email OTP.',
                prefixIcon: Icon(Icons.lock_outline, size: 19),
              ),
            ),
          ],
          const SizedBox(height: 14),
          AppButton(
              label: 'Verify & login',
              loading: _busy || auth.loading,
              onPressed: _verifyCode),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: () => setState(() => _step = 0),
                child: const Text('Change email'),
              ),
              TextButton(
                onPressed: _secondsLeft == 0 ? _sendCode : null,
                child: Text(
                  _secondsLeft == 0
                      ? 'Resend code'
                      : 'Resend in ${_secondsLeft}s',
                  style: TextStyle(
                      color: _secondsLeft == 0
                          ? AppColors.primary
                          : AppColors.textTertiary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _passwordStep(AuthProvider auth) {
    return Form(
      key: _passwordFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
          const SizedBox(height: 16),
          TextFormField(
            controller: _passwordController,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            validator: (value) =>
                (value ?? '').isEmpty ? 'Enter your password' : null,
            decoration: const InputDecoration(
              labelText: 'Password',
              prefixIcon: Icon(Icons.lock_outline, size: 19),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => context.push('/password-reset'),
              child: const Text('Forgot password?'),
            ),
          ),
          const SizedBox(height: 8),
          AppButton(
            label: 'Log in with password',
            loading: _busy || auth.loading,
            onPressed: _passwordLogin,
          ),
        ],
      ),
    );
  }

  Widget _phoneStep(AuthProvider auth) {
    return Form(
      key: _codeFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.divider),
                ),
                child: const Text('+91',
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: Validators.phone,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600),
                  decoration: const InputDecoration(
                      hintText: 'Mobile number', counterText: ''),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          AppButton(
              label: 'Create account & continue',
              loading: _busy || auth.loading,
              onPressed: _verifyCode),
        ],
      ),
    );
  }
}
