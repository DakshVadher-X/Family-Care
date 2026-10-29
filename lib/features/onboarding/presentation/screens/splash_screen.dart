import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:familycare/widgets/family_care_logo.dart';
import 'package:familycare/screens/login_screen.dart';
import 'package:familycare/screens/home_screen.dart';
import 'package:familycare/screens/onboarding_screen.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;
  Timer? _splashTimer;
  Timer? _statusTimer;
  bool _isNavigated = false;
  String _loadingStatus = 'Initializing Secure Health Vault...';

  @override
  void initState() {
    super.initState();

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _scaleAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutBack),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: const Interval(0.0, 0.7, curve: Curves.easeIn),
    );

    _animController.forward();

    // Staggered status message for authentic mobile feel
    _statusTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _loadingStatus = 'Synchronizing Family Telemetry...';
        });
      }
    });

    _checkSessionAndNavigate();
  }

  Future<bool> _verifySession() async {
    try {
      final token = await AuthService.getSessionToken();
      if (token == null || token.isEmpty) return false;

      // Require real, server-verified session validation
      final isValid = await AuthService.validateSession();
      if (!isValid) return false;

      final user = await AuthService.getUserModel();
      if (user.id.isEmpty) return false;

      AuthService.currentUserNotifier.value = user;
      await AuthService.initUserData();
      return true;
    } catch (e) {
      debugPrint('SplashScreen: session verification error: $e');
      return false;
    }
  }

  void _checkSessionAndNavigate() {
    final timerCompleter = Completer<void>();
    _splashTimer = Timer(const Duration(milliseconds: 2200), () {
      if (!timerCompleter.isCompleted) {
        timerCompleter.complete();
      }
    });

    Future.wait([_verifySession(), timerCompleter.future])
        .then((results) {
          if (!mounted || _isNavigated) return;
          _isNavigated = true;

          final bool isAuthenticated = results[0] as bool;
          _navigateToNextScreen(isAuthenticated: isAuthenticated);
        })
        .catchError((e) {
          debugPrint('SplashScreen: navigation error: $e');
          if (!mounted || _isNavigated) return;
          _isNavigated = true;
          _navigateToNextScreen(isAuthenticated: false);
        });
  }

  Future<void> _navigateToNextScreen({required bool isAuthenticated}) async {
    if (!mounted) return;

    HapticFeedback.lightImpact();

    Widget nextScreen;
    if (isAuthenticated) {
      nextScreen = const HomeScreen();
    } else {
      final prefs = await SharedPreferences.getInstance();
      final bool onboardingDone = prefs.getBool('fc_onboarding_done') ?? false;
      if (!onboardingDone) {
        nextScreen = const OnboardingScreen();
      } else {
        nextScreen = const LoginScreen();
      }
    }

    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 550),
        pageBuilder: (context, animation, secondaryAnimation) => nextScreen,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeInOut,
            ),
            child: child,
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _splashTimer?.cancel();
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF070E1A),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.2),
            radius: 1.2,
            colors: [Color(0xFF0F223D), Color(0xFF091424), Color(0xFF070E1A)],
            stops: [0.0, 0.55, 1.0],
          ),
        ),
        child: SafeArea(
          child: AnimatedBuilder(
            animation: _animController,
            builder: (context, child) {
              return FadeTransition(
                opacity: _fadeAnimation,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Spacer(flex: 3),

                      // Animated Pulsing Halo + Brand Hero Logo
                      Transform.scale(
                        scale: _scaleAnimation.value,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Soft ambient background aura
                            Container(
                              width: 140,
                              height: 140,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(
                                  0xFF2563EB,
                                ).withValues(alpha: 0.15),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(
                                      0xFF1D4ED8,
                                    ).withValues(alpha: 0.25),
                                    blurRadius: 50,
                                    spreadRadius: 10,
                                  ),
                                ],
                              ),
                            ),
                            // Brand Logo
                            const FamilyCareLogo(size: 110),
                          ],
                        ),
                      ),

                      const SizedBox(height: 28),

                      // Platform Badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF2563EB,
                          ).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(
                              0xFF2563EB,
                            ).withValues(alpha: 0.35),
                            width: 1,
                          ),
                        ),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.shield_rounded,
                                size: 12,
                                color: Color(0xFF60A5FA),
                              ),
                              SizedBox(width: 5),
                              Text(
                                'HEALTHSPHERE PLATFORM',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF93C5FD),
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 14),

                      // App Name
                      const Text(
                        'FamilyCare',
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 1.1,
                        ),
                      ),

                      const SizedBox(height: 6),

                      // Tagline
                      const Text(
                        'Smart Family Health Management — Everywhere You Need It',
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0xFF94A3B8),
                          fontWeight: FontWeight.w400,
                          letterSpacing: 0.2,
                        ),
                        textAlign: TextAlign.center,
                      ),

                      const Spacer(flex: 2),

                      // Sleek Loading Capsule
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(30),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Color(0xFF60A5FA),
                                ),
                                backgroundColor: Colors.white12,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Flexible(
                              child: Text(
                                _loadingStatus,
                                style: const TextStyle(
                                  color: Color(0xFFCBD5E1),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const Spacer(flex: 2),

                      // Security & Version Stamp (Guaranteed zero overflow)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock_outline_rounded,
                                size: 12,
                                color: Color(0xFF64748B),
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Family Health Platform  •  Secure Local Vault  •  v1.0.0',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                  letterSpacing: 0.4,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
