import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../state/auth_provider.dart';

/// Animated brand splash shown for a beat while the session and location are
/// restored — brand-red canvas, logo mark that scales in, wordmark that slides
/// up, and a thin loading bar underneath.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  late final Animation<double> _logoScale = Tween<double>(begin: 0.6, end: 1).animate(
    CurvedAnimation(parent: _controller, curve: const Interval(0, 0.6, curve: Curves.easeOutBack)),
  );
  late final Animation<double> _logoFade = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.4, curve: Curves.easeOut),
  );
  late final Animation<Offset> _textSlide = Tween<Offset>(
    begin: const Offset(0, 0.9),
    end: Offset.zero,
  ).animate(CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.35, 1, curve: Curves.easeOutCubic),
  ));

  Timer? _navTimer;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _navTimer = Timer(const Duration(milliseconds: 1500), _goNext);
  }

  /// Splash → home (the router redirect sends customers, partners and riders to
  /// their own apps, and logged-out users to the login screen).
  void _goNext() {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    if (auth.status == AuthStatus.unknown) {
      // Session restore is still running — check again shortly.
      _navTimer = Timer(const Duration(milliseconds: 400), _goNext);
      return;
    }
    context.go('/home');
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFE23744),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FadeTransition(
              opacity: _logoFade,
              child: ScaleTransition(
                scale: _logoScale,
                child: Container(
                  width: 108,
                  height: 108,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: const Center(child: _PlateMark(size: 62)),
                ),
              ),
            ),
            const SizedBox(height: 22),
            SlideTransition(
              position: _textSlide,
              child: FadeTransition(
                opacity: _logoFade,
                child: const Column(
                  children: [
                    Text(
                      'zomato',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      "India's favourite food app",
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 40),
            SizedBox(
              width: 120,
              height: 3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: const LinearProgressIndicator(
                  backgroundColor: Colors.white24,
                  valueColor: AlwaysStoppedAnimation(Colors.white),
                  minHeight: 3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// Small vector plate mark (no image assets needed, sharp at any DPI).
class _PlateMark extends StatelessWidget {
  const _PlateMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _PlatePainter());
  }
}

class _PlatePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const red = Color(0xFFE23744);
    final center = Offset(size.width / 2, size.height / 2);
    final white = Paint()..color = Colors.white;
    final redPaint = Paint()
      ..color = red
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.055
      ..strokeCap = StrokeCap.round;

    // plate rim
    canvas.drawCircle(center, size.width * 0.44, redPaint);
    // dome (food)
    final dome = Rect.fromCircle(center: center.translate(0, size.height * 0.06),
        radius: size.width * 0.26);
    canvas.drawArc(dome, 3.14159, 3.14159, false, redPaint);
    // steam curls
    for (final dx in [-0.16, 0.0, 0.16]) {
      final path = Path()
        ..moveTo(center.dx + size.width * dx, center.dy - size.height * 0.10)
        ..quadraticBezierTo(
          center.dx + size.width * (dx + 0.08),
          center.dy - size.height * 0.22,
          center.dx + size.width * dx,
          center.dy - size.height * 0.32,
        );
      canvas.drawPath(path, redPaint..strokeWidth = size.width * 0.04);
    }
    // veg dot
    canvas.drawCircle(center.translate(0, size.height * 0.02), size.width * 0.05, white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
