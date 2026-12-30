import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_client.dart';
import '../../core/config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../state/auth_provider.dart';

/// Zomato-style login: Google / Gmail OTP first, mobile number as the fallback.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String? _pendingGoogleToken;
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController(text: '9999999999');
  bool _usePassword = false;
  bool _submitting = false;
  bool _googleBusy = false;
  bool _showDemo = false;

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    if (!_formKey.currentState!.validate()) return;
    final phone = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    setState(() => _submitting = true);

    final auth = context.read<AuthProvider>();
    final hasPassword = await auth.checkPhoneHasPassword(phone);

    if (hasPassword) {
      setState(() {
        _usePassword = true;
        _submitting = false;
      });
      await _loginWithPassword(phone);
      return;
    }

    final sent = await auth.sendOtp(phone);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (sent) {
      context.push('/otp', extra: phone);
    } else {
      AppSnack.show(context, auth.error ?? 'Could not send OTP', error: true);
    }
  }

  Future<void> _loginWithPassword(String phone) async {
    final password = await _askPassword();
    if (password == null || password.isEmpty) return;
    final auth = context.read<AuthProvider>();
    final ok = await auth.loginWithPassword(phone: phone, password: password);
    if (!mounted) return;
    if (ok) {
      context.go(auth.user?.role == 'restaurant' ? '/partner' : '/home');
    } else {
      AppSnack.show(context, auth.error ?? 'Login failed', error: true);
    }
  }

  Future<String?> _askPassword() {
    final controller = TextEditingController();
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Enter your password',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Use the password you set for this account.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Password'),
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Log in',
              onPressed: () => Navigator.pop(context, controller.text),
            ),
          ],
        ),
      ),
    );
  }

  /// Real Google sign-in. Needs OAuth client ids — see docs/MOBILE.md.
  Future<void> _signInWithGoogle() async {
    final auth = context.read<AuthProvider>();
    setState(() => _googleBusy = true);
    try {
      final google = GoogleSignIn(
        scopes: const ['email', 'profile'],
        clientId: kIsWeb
            ? (AppConfig.googleClientId.isEmpty ? null : AppConfig.googleClientId)
            : null,
        serverClientId: AppConfig.googleServerClientId.isEmpty
            ? null
            : AppConfig.googleServerClientId,
      );
      final account = await google.signIn();
      if (account == null) return; // cancelled by the user
      final tokens = await account.authentication;
      final idToken = tokens.idToken;
      if (idToken == null || idToken.isEmpty) {
        if (!mounted) return;
        AppSnack.show(
          context,
          'Google did not return an ID token. Set GOOGLE_SERVER_CLIENT_ID (Android) — see docs/MOBILE.md.',
          error: true,
        );
        return;
      }
      _pendingGoogleToken = idToken;
      final result = await auth.loginWithGoogleIdToken(idToken, name: account.displayName);
      if (!mounted) return;
      if (result == 'ok') {
        context.go(auth.user?.role == 'restaurant' ? '/partner' : '/home');
      } else if (result == 'needs_phone') {
        await _askPhoneForSignup(email: account.email);
      } else {
        AppSnack.show(context, auth.error ?? 'Google login failed', error: true);
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      AppSnack.show(
        context,
        e.code == 'sign_in_failed'
            ? 'Google sign-in is not fully configured (SHA-1 / client ID). See docs/MOBILE.md.'
            : 'Google sign-in: ${e.message ?? e.code}',
        error: true,
      );
    } catch (e) {
      if (!mounted) return;
      AppSnack.show(context, 'Google login failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  /// First-time Google / email users still need a phone number, like Zomato.
  Future<void> _askPhoneForSignup({String? email}) async {
    final controller = TextEditingController();
    final auth = context.read<AuthProvider>();
    final phone = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Mobile number'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${email ?? auth.pendingEmail ?? 'Your account'} will be linked to this number.',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.phone,
              maxLength: 10,
              autofocus: true,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration:
                  const InputDecoration(hintText: '10-digit mobile number', counterText: ''),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (phone == null || phone.length != 10 || !mounted) return;

    final token = _pendingGoogleToken;
    final result = token != null
        ? await auth.loginWithGoogleIdToken(token, phone: phone)
        : await auth.verifyEmailOtp(
            email: auth.pendingEmail ?? email ?? '',
            code: '',
            phone: phone,
          );
    if (!mounted) return;
    if (result == 'ok') {
      context.go(auth.user?.role == 'restaurant' ? '/partner' : '/home');
    } else {
      AppSnack.show(context, auth.error ?? 'Could not create the account', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final busy = _submitting || auth.loading || _googleBusy;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 10),
              // ---- Brand ------------------------------------------------
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x33E23744),
                          blurRadius: 16,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Text('🍽️', style: TextStyle(fontSize: 27)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('zomato',
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                              color: AppColors.primary)),
                      Text('India\'s favourite food app',
                          style: TextStyle(
                              fontSize: 10.5, color: AppColors.textTertiary)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 26),
              const Text('Welcome back 👋',
                  style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900, height: 1.15)),
              const SizedBox(height: 8),
              const Text(
                'Log in or create an account in seconds — Google, Gmail OTP or your mobile number.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.5),
              ),
              const SizedBox(height: 24),

              // ---- Social logins (official Google button) ---------------
              _GoogleButton(busy: busy, onPressed: _signInWithGoogle),
              const SizedBox(height: 10),
              _SsoButton(
                icon: Icons.alternate_email,
                label: 'Continue with Gmail OTP',
                busy: busy,
                onPressed: () => context.push('/email-login'),
              ),

              const SizedBox(height: 22),
              Row(
                children: [
                  const Expanded(child: Divider(color: AppColors.divider)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text('or use your mobile number',
                        style: TextStyle(fontSize: 11, color: AppColors.textTertiary)),
                  ),
                  const Expanded(child: Divider(color: AppColors.divider)),
                ],
              ),
              const SizedBox(height: 18),

              // ---- Mobile number ---------------------------------------
              Form(
                key: _formKey,
                child: Row(
                  children: [
                    Container(
                      height: 54,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.canvas,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.divider),
                      ),
                      child: const Text('+91',
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: Validators.phone,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                        decoration: const InputDecoration(
                          hintText: 'Mobile number',
                          counterText: '',
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 16, vertical: 17),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              AppButton(
                label: _usePassword ? 'Continue with password' : 'Send OTP',
                loading: _submitting || auth.loading,
                onPressed: _usePassword ? () => _loginWithPassword(
                      _phoneController.text.replaceAll(RegExp(r'\D'), '')) : _continue,
              ),
              if (_usePassword)
                Center(
                  child: TextButton.icon(
                    onPressed: () async {
                      final phone = _phoneController.text.replaceAll(RegExp(r'\D'), '');
                      final sent = await auth.sendOtp(phone);
                      if (!context.mounted) return;
                      if (sent) {
                        context.push('/otp', extra: phone);
                      } else {
                        AppSnack.show(context, auth.error ?? 'Could not send OTP',
                            error: true);
                      }
                    },
                    icon: const Icon(Icons.sms_outlined, size: 16),
                    label: const Text('Use OTP instead'),
                  ),
                ),

              const SizedBox(height: 22),
              // ---- Demo + server (dev helpers) -------------------------
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _showDemo = !_showDemo),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAFAFA),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.divider),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.science_outlined,
                          size: 16, color: AppColors.textSecondary),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text('Demo accounts for testing',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                      Icon(_showDemo ? Icons.expand_less : Icons.expand_more,
                          size: 18, color: AppColors.textTertiary),
                    ],
                  ),
                ),
              ),
              AnimatedCrossFade(
                firstChild: const SizedBox(width: double.infinity),
                secondChild: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAFAFA),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.divider),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Customer: 9999999999 / demo1234\n'
                        'Partner: 8800000000 / demo1234\n'
                        'Rider: 9000000001 / demo1234\n'
                        'Admin (web): 7000000000 / admin1234',
                        style: const TextStyle(
                            fontSize: 11.5,
                            height: 1.6,
                            color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: _continue,
                        child: const Text(
                          'Tap to continue as demo customer →',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                crossFadeState:
                    _showDemo ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                duration: const Duration(milliseconds: 200),
              ),
              if (!kIsWeb) ...[
                const SizedBox(height: 12),
                _ServerRow(onChanged: () => setState(() {})),
              ],
              const SizedBox(height: 18),
              const Center(
                child: Text(
                  'By continuing you agree to our Terms of Service\nand Privacy Policy.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textTertiary, height: 1.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Google's official sign-in button styling: white surface, light grey border,
/// the real "G" mark and dark grey label.
class _GoogleButton extends StatelessWidget {
  const _GoogleButton({required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      width: double.infinity,
      child: OutlinedButton(
        onPressed: busy ? null : onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFFDADCE0)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          elevation: 0,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF4285F4)),
              )
            else
              Image.asset(
                'assets/brand/google_g.png',
                width: 20,
                height: 20,
                filterQuality: FilterQuality.high,
                errorBuilder: (_, __, ___) => const Icon(Icons.g_mobiledata, size: 24),
              ),
            const SizedBox(width: 12),
            const Text(
              'Continue with Google',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF3C4043),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Secondary SSO / email button in the same visual language.
class _SsoButton extends StatelessWidget {
  const _SsoButton({
    required this.icon,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      width: double.infinity,
      child: OutlinedButton(
        onPressed: busy ? null : onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFFDADCE0)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: 12),
            Text(
              label,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF3C4043),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small dev affordance: shows which backend this build talks to and lets you
/// change it without rebuilding (emulator → USB → Wi-Fi).
class _ServerRow extends StatelessWidget {
  const _ServerRow({required this.onChanged});

  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final current = AppConfig.apiBaseUrl.replaceFirst('/api/v1', '');
    return Center(
      child: InkWell(
        onTap: () => _edit(context),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.dns_outlined, size: 13, color: AppColors.textTertiary),
              const SizedBox(width: 6),
              Text('Server: $current',
                  style: const TextStyle(fontSize: 11, color: AppColors.textTertiary)),
              const SizedBox(width: 6),
              const Text('change',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context) async {
    final controller = TextEditingController(
      text: AppConfig.apiBaseUrl.replaceFirst('/api/v1', ''),
    );
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Backend server'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Phone (USB): localhost:8000\nWi-Fi: 192.168.x.x:8000\nEmulator: 10.0.2.2:8000',
              style: TextStyle(fontSize: 11.5, height: 1.6, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'localhost:8000'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (value == null || value.isEmpty) return;
    await AppConfig.setRuntimeBaseUrl(value);
    onChanged();
  }
}
