import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../state/auth_provider.dart';

/// Gmail / email OTP login — same flow as Zomato: email → 6-digit code →
/// (first time only) mobile number, and you are in.
class EmailLoginScreen extends StatefulWidget {
  const EmailLoginScreen({super.key});

  @override
  State<EmailLoginScreen> createState() => _EmailLoginScreenState();
}

class _EmailLoginScreenState extends State<EmailLoginScreen> {
  final _emailFormKey = GlobalKey<FormState>();
  final _codeFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _phoneController = TextEditingController();
  final _codeFocus = FocusNode();

  int _step = 0; // 0 = email, 1 = code, 2 = phone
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
      AppSnack.show(context, auth.error ?? 'Could not send the code', error: true);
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
      phone: _step == 2 ? _phoneController.text.trim() : null,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case 'ok':
        AppSnack.show(context, 'Signed in as ${auth.user?.name ?? 'you'}');
        context.go(auth.user?.role == 'restaurant' ? '/partner' : '/home');
        break;
      case 'needs_phone':
        setState(() => _step = 2);
        AppSnack.show(context, 'Please add a mobile number — your account is created with it');
        break;
      default:
        AppSnack.show(context, auth.error ?? 'Wrong or expired code', error: true);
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
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
        ),
        title: const Text('Login with email'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Continue with Gmail',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(
                _step == 0
                    ? 'We will email you a 6-digit verification code.'
                    : _step == 1
                        ? 'Enter the 6-digit code we sent to $_sentTo'
                        : 'Add your mobile number to finish creating the account.',
                style: const TextStyle(
                    fontSize: 13.5, color: AppColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 24),
              if (_step == 0) _emailStep(auth) else if (_step == 1) _codeStep(auth) else _phoneStep(auth),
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
              if (!RegExp(r'^[\w.\-+]+@[\w.\-]+\.[A-Za-z]{2,}$').hasMatch(value)) {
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
          AppButton(label: 'Send code', loading: _busy || auth.loading, onPressed: _sendCode),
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
            decoration: const InputDecoration(hintText: '••••••', counterText: ''),
          ),
          const SizedBox(height: 14),
          AppButton(label: 'Verify & login', loading: _busy || auth.loading, onPressed: _verifyCode),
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
                  _secondsLeft == 0 ? 'Resend code' : 'Resend in ${_secondsLeft}s',
                  style: TextStyle(
                      color:
                          _secondsLeft == 0 ? AppColors.primary : AppColors.textTertiary),
                ),
              ),
            ],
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
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.divider),
                ),
                child: const Text('+91',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: Validators.phone,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  decoration: const InputDecoration(hintText: 'Mobile number', counterText: ''),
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
