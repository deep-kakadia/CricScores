import 'package:flutter/material.dart';
import 'home/home_screen.dart' as _home;

class SplashScreen extends StatefulWidget {
  /// When false the animation still plays but the screen does not navigate
  /// anywhere. AuthGate uses that mode: it decides the destination itself
  /// once the stored session has been restored.
  const SplashScreen({super.key, this.autoAdvance = true});

  final bool autoAdvance;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _logoController;
  late final AnimationController _taglineController;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;
  late final Animation<double> _taglineFade;

  @override
  void initState() {
    super.initState();

    // Logo: fade-in + scale
    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _logoFade = CurvedAnimation(
      parent: _logoController,
      curve: Curves.easeOut,
    );
    _logoScale = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
    );

    // Tagline: fade in then fade out
    _taglineController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    // 0.0 → 0.27: fade in (~600ms)
    // 0.27 → 0.73: hold (~1000ms)
    // 0.73 → 1.0: fade out (~600ms)
    _taglineFade = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.0).chain(CurveTween(curve: Curves.easeOut)),
        weight: 27,
      ),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 46),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.easeIn)),
        weight: 27,
      ),
    ]).animate(_taglineController);

    _runSequence();
  }

  Future<void> _runSequence() async {
    // Every step re-checks `mounted` before touching a controller.
    //
    // This screen can be swapped out mid-sequence — AuthGate replaces it as
    // soon as the stored session resolves — and calling forward() on a
    // disposed AnimationController throws
    // "AnimationController.forward() called after dispose()".

    // 1. Logo fades + scales in
    if (!mounted) return;
    await _logoController.forward();

    // 2. Hold logo briefly
    if (!mounted) return;
    await Future.delayed(const Duration(milliseconds: 400));

    // 3. Tagline fade in / hold / fade out
    if (!mounted) return;
    await _taglineController.forward();

    // 4. Move on to home
    if (!mounted || !widget.autoAdvance) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 600),
        pageBuilder: (_, __, ___) => const _home.HomeScreen(),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _logoController.dispose();
    _taglineController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FadeTransition(
              opacity: _logoFade,
              child: ScaleTransition(
                scale: _logoScale,
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF1B5E20).withValues(alpha: 0.4),
                        blurRadius: 30,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(14),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      'assets/icon.png',
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            FadeTransition(
              opacity: _logoFade,
              child: const Text(
                'CricScores',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 60),
            FadeTransition(
              opacity: _taglineFade,
              child: const Text(
                'Powered by Deep Kakadiya',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
