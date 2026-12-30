import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../state/auth_provider.dart';
import '../../state/cart_provider.dart';
import '../../state/order_provider.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.phone});

  final String phone;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();
  final _nameController = TextEditingController();
  Timer? _timer;
  int _secondsLeft = 30;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
    // In development the backend echoes the OTP; prefill it so testing is easy.
    final debugOtp = context.read<AuthProvider>().lastDebugOtp;
    if (debugOtp != null && debugOtp.isNotEmpty) {
      _otpController.text = debugOtp;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) AppSnack.show(context, 'Dev mode: OTP auto-filled ($debugOtp)');
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _startTimer() {
    setState(() => _secondsLeft = 30);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsLeft <= 1) {
        timer.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  Future<void> _verify() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    final auth = context.read<AuthProvider>();
    final ok = await auth.verifyOtp(
      phone: widget.phone,
      code: _otpController.text.trim(),
      name: _nameController.text.trim().isEmpty ? null : _nameController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      await context.read<CartProvider>().load(silent: true);
      await context.read<OrderProvider>().loadAll();
      if (!mounted) return;
      context.go('/home');
    } else {
      AppSnack.show(context, auth.error ?? 'Invalid OTP', error: true);
    }
  }

  Future<void> _resend() async {
    final auth = context.read<AuthProvider>();
    final sent = await auth.sendOtp(widget.phone);
    if (!mounted) return;
    if (sent) {
      _startTimer();
      AppSnack.show(context, 'OTP resent to +91 ${widget.phone}');
    } else {
      AppSnack.show(context, auth.error ?? 'Could not resend', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(leading: const BackButton()),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Verify your number',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(
                'We sent a 6-digit code to +91 ${widget.phone}. '
                'In development the code is also printed in the API response.',
                style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.45),
              ),
              const SizedBox(height: 26),
              TextFormField(
                controller: _otpController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                autofocus: true,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: Validators.otp,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 10),
                decoration: const InputDecoration(hintText: '••••••', counterText: ''),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'Your name (optional, for new accounts)',
                  prefixIcon: Icon(Icons.person_outline, size: 18),
                ),
              ),
              const SizedBox(height: 22),
              AppButton(
                label: 'Verify & continue',
                loading: _submitting || auth.loading,
                onPressed: _verify,
              ),
              const SizedBox(height: 14),
              Center(
                child: _secondsLeft > 0
                    ? Text(
                        'Resend OTP in ${_secondsLeft}s',
                        style: const TextStyle(fontSize: 12.5, color: AppColors.textTertiary),
                      )
                    : TextButton(
                        onPressed: _resend,
                        child: const Text('Resend OTP'),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
