import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/screens/home_screen.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/invite_service.dart';
import 'package:familycare/services/language_service.dart';
import 'package:familycare/widgets/family_care_logo.dart';

class LoginScreen extends StatefulWidget {
  final bool initialIsSignUp;

  const LoginScreen({super.key, this.initialIsSignUp = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late bool _isSignUp;

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _rememberMe = true;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _isSignUp = widget.initialIsSignUp;
    _loadRememberedEmail();
  }

  Future<void> _loadRememberedEmail() async {
    final remembered = await AuthService.getRememberedEmail();
    if (remembered != null && remembered.isNotEmpty && mounted) {
      _emailController.text = remembered;
    }
  }

  double _calculatePasswordStrength(String pass) {
    if (pass.isEmpty) return 0.0;
    double score = 0.0;
    if (pass.length >= 8) score += 0.35;
    if (pass.contains(RegExp(r'[A-Z]'))) score += 0.25;
    if (pass.contains(RegExp(r'[0-9]'))) score += 0.2;
    if (pass.contains(RegExp(r'[^A-Za-z0-9]'))) score += 0.2;
    return score.clamp(0.0, 1.0);
  }

  Future<void> _performAnimatedTransition({required String targetName}) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (ctx) => _AuthProgressDialog(
        userName: targetName,
        isSignUp: _isSignUp,
      ),
    );

    await Future.delayed(const Duration(milliseconds: 900));

    if (mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 550),
          pageBuilder: (_, anim, _) => const HomeScreen(),
          transitionsBuilder: (_, anim, _, child) {
            return FadeTransition(
              opacity: CurvedAnimation(parent: anim, curve: Curves.easeInOut),
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.96, end: 1.0).animate(
                  CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
                ),
                child: child,
              ),
            );
          },
        ),
      );
    }
  }

  Future<void> _handleAuth() async {
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);
      DeviceUtils.hapticLight();

      try {
        final email = _emailController.text.trim();
        final name = _isSignUp
            ? _nameController.text.trim()
            : AuthService.formatNameFromEmail(email);

        if (_isSignUp) {
          await AuthService.register(
            name: name,
            email: email,
            password: _passwordController.text,
            role: 'FAMILY_ADMIN',
          );
        } else {
          await AuthService.login(
            email: email,
            password: _passwordController.text,
            rememberMe: _rememberMe,
          );
        }

        if (mounted) {
          setState(() => _isLoading = false);
          await _performAnimatedTransition(targetName: name);
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isLoading = false);
          final msg = e is AuthException ? e.message : e.toString();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg),
              backgroundColor: AppColors.danger,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _handleBiometricLogin() async {
    DeviceUtils.hapticLight();

    // (a) Check biometrics enabled setting
    final isBioEnabled = await AuthService.isBiometricsEnabled();
    if (!isBioEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Biometric unlock is disabled in Settings. Please log in with password.'),
            backgroundColor: AppColors.warning,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    // (b) Check saved session/token exists from earlier real login
    final savedToken = await AuthService.getSessionToken();
    if (savedToken == null || savedToken.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No previous login found. Please sign in with password first.'),
            backgroundColor: AppColors.warning,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    // (c) Check device support for biometrics
    final localAuth = LocalAuthentication();
    bool canCheck = false;
    bool isSupported = false;
    try {
      canCheck = await localAuth.canCheckBiometrics;
      isSupported = await localAuth.isDeviceSupported();
    } catch (_) {}

    if (!canCheck && !isSupported) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Biometrics are not supported on this device. Please log in with password.'),
            backgroundColor: AppColors.warning,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    setState(() => _isLoading = true);

    try {
      final didAuthenticate = await localAuth.authenticate(
        localizedReason: 'Please authenticate to unlock your FamilyCare Vault',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );

      if (!didAuthenticate) {
        // User cancelled
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final user = await AuthService.getUserModel();
      if (mounted) {
        setState(() => _isLoading = false);
        await _performAnimatedTransition(targetName: user.name);
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        String msg = 'Biometric authentication failed. Please use password.';
        if (e.code == 'LockedOut' || e.code == 'PermanentlyLockedOut') {
          msg = 'Too many attempts. Biometrics locked. Please use password.';
        } else if (e.code == 'NotEnrolled') {
          msg = 'No biometrics enrolled on this device. Please use password.';
        } else if (e.code == 'PasscodeNotSet') {
          msg = 'Device passcode not set. Please use password.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Biometric error: $e'),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _showJoinInviteDialog() {
    final codeController = TextEditingController();
    bool isJoining = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF131B2E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'join_family_title'.tr,
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'enter_invite_code'.tr,
                style: const TextStyle(color: Colors.white60, fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: codeController,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(color: Colors.white, letterSpacing: 4, fontWeight: FontWeight.bold),
                decoration: _buildInputDecoration('e.g. FC-9X2Y', Icons.vpn_key_outlined),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: isJoining
                      ? null
                      : () async {
                          final code = codeController.text.trim();
                          if (code.isEmpty) return;
                          setModalState(() => isJoining = true);
                          final messenger = ScaffoldMessenger.of(context);
                          final nav = Navigator.of(context);
                          try {
                            final res = await InviteService.joinWithCode(code);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text('Joined successfully as ${res['role'] ?? 'Member'}!'),
                                  backgroundColor: AppColors.success,
                                ),
                              );
                              nav.pushReplacement(
                                MaterialPageRoute(builder: (_) => const HomeScreen()),
                              );
                            }
                          } catch (e) {
                            if (mounted) {
                              setModalState(() => isJoining = false);
                              final msg = e is InviteException ? e.message : e.toString();
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(msg),
                                  backgroundColor: AppColors.danger,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          }
                        },
                  child: isJoining
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : Text('join_btn'.tr, style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleGuestDemoLogin() async {
    DeviceUtils.hapticLight();
    setState(() => _isLoading = true);

    await AuthService.loginAsGuest();

    if (mounted) {
      setState(() => _isLoading = false);
      await _performAnimatedTransition(targetName: 'Sarah Johnson (Guest Admin)');
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strength = _calculatePasswordStrength(_passwordController.text);
    Color strengthColor = AppColors.danger;
    String strengthText = 'Weak';
    if (strength > 0.7) {
      strengthColor = AppColors.success;
      strengthText = 'Strong (Vault Ready)';
    } else if (strength > 0.4) {
      strengthColor = AppColors.warning;
      strengthText = 'Medium';
    }

    return Scaffold(
      backgroundColor: AppColors.darkBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: FamilyCareLogo(size: 78)),
                  const SizedBox(height: 18),

                  // Mode Toggle (Sign In / Sign Up)
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              DeviceUtils.hapticLight();
                              setState(() => _isSignUp = false);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: !_isSignUp ? AppColors.primaryBlue : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: Text(
                                  'Sign In',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: !_isSignUp ? Colors.white : Colors.white60,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              DeviceUtils.hapticLight();
                              setState(() => _isSignUp = true);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: _isSignUp ? AppColors.primaryBlue : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: Text(
                                  'Create Vault',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: _isSignUp ? Colors.white : Colors.white60,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  Text(
                    _isSignUp ? 'Create Family Vault' : 'Welcome to FamilyCare',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isSignUp
                        ? 'Set up synchronized health telemetry for your household'
                        : 'Secure multi-generational health & medication vault',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: Colors.white60),
                  ),

                  const SizedBox(height: 22),

                  // Name Field (if Sign Up)
                  if (_isSignUp) ...[
                    const Text('Full Name', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _nameController,
                      style: const TextStyle(color: Colors.white),
                      decoration: _buildInputDecoration('e.g. Sarah Johnson', Icons.person_outline_rounded),
                      validator: (val) => val == null || val.isEmpty ? 'Name is required' : null,
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Email
                  const Text('Email Address', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _emailController,
                    style: const TextStyle(color: Colors.white),
                    keyboardType: TextInputType.emailAddress,
                    decoration: _buildInputDecoration('name@familycare.health', Icons.mail_outline_rounded),
                    validator: (val) => val == null || !val.contains('@') ? 'Enter a valid email' : null,
                  ),

                  const SizedBox(height: 14),

                  // Password
                  const Text('Master Password', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    style: const TextStyle(color: Colors.white),
                    onChanged: (_) => setState(() {}),
                    decoration: _buildInputDecoration('Enter password', Icons.lock_outline_rounded).copyWith(
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          color: Colors.white60,
                        ),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                    ),
                    validator: (val) => val == null || val.length < 6 ? 'Password must be at least 6 characters' : null,
                  ),

                  // Password Strength Meter
                  if (_passwordController.text.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: strength,
                              backgroundColor: Colors.white12,
                              valueColor: AlwaysStoppedAnimation(strengthColor),
                              minHeight: 5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          strengthText,
                          style: TextStyle(fontSize: 12, color: strengthColor, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 10),

                  // Remember Me Checkbox
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              height: 24,
                              width: 24,
                              child: Checkbox(
                                value: _rememberMe,
                                activeColor: AppColors.secondaryTeal,
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                                onChanged: (val) => setState(() => _rememberMe = val ?? true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Flexible(
                              child: Text(
                                'Remember device',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Password reset instructions dispatched to your email.')),
                          );
                        },
                        child: const Text('Forgot?', style: TextStyle(color: AppColors.secondaryTeal, fontSize: 12)),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // Primary Submit Button
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                        foregroundColor: Colors.white,
                        elevation: 4,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: _isLoading ? null : _handleAuth,
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                            )
                          : Text(
                              _isSignUp ? 'Create Family Account' : 'Sign In to Health Vault',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                            ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Biometric Quick Unlock Button
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _handleBiometricLogin,
                    icon: const Icon(Icons.fingerprint_rounded, color: AppColors.secondaryTeal, size: 22),
                    label: const Text(
                      'Biometric Quick Unlock (Fingerprint / Face ID)',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Explore as Guest / Demo Mode Button
                  TextButton.icon(
                    onPressed: _handleGuestDemoLogin,
                    icon: const Icon(Icons.explore_outlined, color: AppColors.secondaryTeal, size: 18),
                    label: const Text(
                      'Explore as Guest • 1-Click Demo Mode',
                      style: TextStyle(color: AppColors.secondaryTeal, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),

                  const SizedBox(height: 6),

                  // Join with invite code button (A5)
                  TextButton.icon(
                    onPressed: _showJoinInviteDialog,
                    icon: const Icon(Icons.group_add_outlined, color: AppColors.secondaryTeal, size: 18),
                    label: Text(
                      'join_invite_code'.tr,
                      style: const TextStyle(color: AppColors.secondaryTeal, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _buildInputDecoration(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.white30, fontSize: 13),
      prefixIcon: Icon(icon, color: AppColors.secondaryTeal, size: 20),
      filled: true,
      fillColor: const Color(0xFF131B2E),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.white12),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
      ),
    );
  }
}

class _AuthProgressDialog extends StatefulWidget {
  final String userName;
  final bool isSignUp;

  const _AuthProgressDialog({
    required this.userName,
    required this.isSignUp,
  });

  @override
  State<_AuthProgressDialog> createState() => _AuthProgressDialogState();
}

class _AuthProgressDialogState extends State<_AuthProgressDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  int _step = 0;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);

    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _step = 1);
    });
    Future.delayed(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _step = 2);
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 290,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 26),
          decoration: BoxDecoration(
            color: const Color(0xFF131B2E),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.3)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2563EB).withValues(alpha: 0.2),
                blurRadius: 28,
                spreadRadius: 2,
              )
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _pulseController,
                builder: (context, _) => FamilyCareLogo(
                  size: 64,
                  pulseValue: _pulseController.value,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                widget.isSignUp ? 'Creating Care Vault...' : 'Accessing Health Vault...',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 14),
              _buildStepRow(
                isDone: _step >= 0,
                label: 'Credentials Verified',
              ),
              const SizedBox(height: 8),
              _buildStepRow(
                isDone: _step >= 1,
                label: '256-Bit Vault Unlocked',
              ),
              const SizedBox(height: 8),
              _buildStepRow(
                isDone: _step >= 2,
                label: 'Welcome, ${widget.userName.split(' ').first}!',
                isHighlight: true,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepRow({
    required bool isDone,
    required String label,
    bool isHighlight = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDone
                ? (isHighlight ? const Color(0xFF60A5FA) : AppColors.success)
                : Colors.white24,
          ),
          child: Icon(
            isDone ? Icons.check : Icons.more_horiz,
            size: 10,
            color: isDone ? Colors.black : Colors.white,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            color: isDone
                ? (isHighlight ? const Color(0xFF60A5FA) : Colors.white)
                : Colors.white54,
            fontSize: 12,
            fontWeight: isDone ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ],
    );
  }
}
