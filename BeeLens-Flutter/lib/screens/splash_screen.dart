import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'home_screen.dart';
import 'login_screen.dart';
import '../services/api_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  // =========================
  // BeeLense Theme 1 (Honey + Charcoal)
  // =========================
  static const Color primaryHoney = Color(0xFFF6B700); // Honey (Primary / CTA)
  static const Color accentAmber  = Color(0xFFFF7A00); // Amber (Accent)
  static const Color charcoal     = Color(0xFF1F1F1F); // Charcoal (Text/Header)
  static const Color warmCream    = Color(0xFFFFF9E6); // Warm background
  static const Color borderWarm   = Color(0xFFF1E1B3); // Soft border

  final ApiService _api = ApiService();

  late final AnimationController _logoController;
  late final AnimationController _floatController;
  late final AnimationController _textController;

  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _ringRotation;
  late final Animation<double> _textSlideAnimation;

  @override
  void initState() {
    super.initState();
    _initializeAnimations();
    _startAnimations();
    _navigateNext();
  }

  void _initializeAnimations() {
    _logoController = AnimationController(
      duration: const Duration(milliseconds: 1800),
      vsync: this,
    );

    _floatController = AnimationController(
      duration: const Duration(seconds: 20),
      vsync: this,
    )..repeat();

    _textController = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeIn),
    );

    _scaleAnimation = Tween<double>(begin: 0.3, end: 1).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.elasticOut),
    );

    _ringRotation = Tween<double>(begin: 0, end: 2 * math.pi).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.linear),
    );

    _textSlideAnimation = Tween<double>(begin: 50, end: 0).animate(
      CurvedAnimation(parent: _textController, curve: Curves.easeOutCubic),
    );
  }

  void _startAnimations() {
    _logoController.forward();
    Future.delayed(const Duration(milliseconds: 600), () {
      _textController.forward();
    });
  }

  Future<void> _navigateNext() async {
    await Future.delayed(const Duration(seconds: 3));
    final loggedIn = await _api.isLoggedIn();
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) =>
            loggedIn ? const HomeScreen() : const LoginScreen(),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 800),
      ),
    );
  }

  @override
  void dispose() {
    _logoController.dispose();
    _floatController.dispose();
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: warmCream,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white,
              warmCream,
              Colors.white,
            ],
          ),
        ),
        child: Stack(
          children: [
            // Floating bees (same vibe as Register/Login)
            _buildFloatingBee(0, true),
            _buildFloatingBee(1, false),
            _buildFloatingBee(2, true),
            _buildFloatingBee(3, false),

            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildLogo(),
                  const SizedBox(height: 40),
                  _buildAppTitle(),
                  const SizedBox(height: 60),
                  _buildLoadingIndicator(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingBee(int index, bool isLeft) {
    return AnimatedBuilder(
      animation: _floatController,
      builder: (context, child) {
        final progress = (_floatController.value + index * 0.22) % 1.0;
        final screenWidth = MediaQuery.of(context).size.width;
        final screenHeight = MediaQuery.of(context).size.height;

        double x;
        if (isLeft) {
          x = screenWidth * (0.05 + (index % 3) * 0.10) +
              math.sin(progress * math.pi * 2) * 18;
        } else {
          x = screenWidth * (0.78 + (index % 3) * 0.06) +
              math.sin(progress * math.pi * 2) * 18;
        }

        final y = screenHeight * progress - 60;
        final opacity = 0.10 + (math.sin(progress * math.pi) * 0.18);
        final rotation = progress * math.pi * 4 + index * 0.4;

        final color = (index % 2 == 0)
            ? primaryHoney.withOpacity(0.9)
            : accentAmber.withOpacity(0.9);

        return Positioned(
          left: x,
          top: y,
          child: Transform.rotate(
            angle: rotation,
            child: Opacity(
              opacity: opacity,
              child: Icon(
                Icons.bug_report_outlined,
                size: 34 + (index % 3) * 8.0,
                color: color,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLogo() {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return AnimatedBuilder(
      animation: Listenable.merge([_logoController, _floatController]),
      builder: (context, child) {
        return FadeTransition(
          opacity: _fadeAnimation,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: Container(
              width: isTablet ? 200 : 180,
              height: isTablet ? 200 : 180,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: borderWarm.withOpacity(0.8)),
                boxShadow: [
                  BoxShadow(
                    color: primaryHoney.withOpacity(0.20),
                    blurRadius: 30,
                    spreadRadius: 5,
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.rotate(
                    angle: _ringRotation.value,
                    child: Container(
                      width: isTablet ? 195 : 175,
                      height: isTablet ? 195 : 175,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(
                          colors: [
                            Colors.transparent,
                            primaryHoney.withOpacity(0.22),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(35),
                    child: Image.asset('assets/images/logo.png'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAppTitle() {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return AnimatedBuilder(
      animation: _textController,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _textSlideAnimation.value),
          child: FadeTransition(
            opacity: _textController,
            child: Column(
              children: [
                Text(
                  'BEE LENS',
                  style: TextStyle(
                    fontSize: isTablet ? 48 : 42,
                    fontWeight: FontWeight.w900,
                    color: primaryHoney,
                    letterSpacing: 4,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: warmCream.withOpacity(0.65),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderWarm.withOpacity(0.8)),
                  ),
                  child: Text(
                    'AI-Powered Bee Detection',
                    style: TextStyle(
                      fontSize: isTablet ? 16 : 14,
                      color: charcoal,
                      letterSpacing: 1,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildLoadingIndicator() {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: warmCream.withOpacity(0.65),
          borderRadius: BorderRadius.circular(40),
          border: Border.all(color: borderWarm.withOpacity(0.6)),
        ),
        child: const SizedBox(
          width: 35,
          height: 35,
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(charcoal),
            strokeWidth: 2.5,
          ),
        ),
      ),
    );
  }
}
