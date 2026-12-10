import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/widgets/family_care_logo.dart';
import 'package:familycare/features/auth/presentation/widgets/password_validator_helper.dart';

class ForgotPasswordScreen extends StatefulWidget {
  final String? initialEmail;

  /// In-memory timestamp of the last OTP email sent across screen opens.
  static DateTime? lastSentTimestamp;

  /// In-memory email address that the last OTP email was sent to.
  static String? lastSentEmail;

  /// Default cooldown duration in seconds.
  static const int defaultCooldownSeconds = 60;

  const ForgotPasswordScreen({super.key, this.initialEmail});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  int _currentStep = 1; // 1: Email, 2: OTP, 3: New Password

  // Step 1: Email
  final _emailFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  String? _step1Error;
  String? _step1ErrorCode;
  String? _step1StatusCode;

  // Step 2: OTP
  final List<TextEditingController> _otpControllers =
      List.generate(AppConfig.otpLength, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes =
      List.generate(AppConfig.otpLength, (_) => FocusNode());
  Timer? _resendTimer;
  int _resendCountdown = 0;
  int _remainingAttempts = 5;
  String? _otpError;
  String? _otpErrorCode;
  String? _otpStatusCode;

  // Step 3: New Password
  final _passwordFormKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialEmail != null && widget.initialEmail!.trim().isNotEmpty) {
      _emailController.text = widget.initialEmail!.trim();
    }
    _initCooldownFromMemory();
  }

  void _initCooldownFromMemory() {
    if (ForgotPasswordScreen.lastSentTimestamp != null) {
      final elapsed = DateTime.now()
          .difference(ForgotPasswordScreen.lastSentTimestamp!)
          .inSeconds;
      if (elapsed < ForgotPasswordScreen.defaultCooldownSeconds) {
        final remaining =
            ForgotPasswordScreen.defaultCooldownSeconds - elapsed;
        _startResendTimer(remaining);
      } else {
        _resendCountdown = 0;
      }
    } else {
      _resendCountdown = 0;
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _otpFocusNodes) {
      f.dispose();
    }
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _startResendTimer([int seconds = 60]) {
    _resendTimer?.cancel();
    setState(() => _resendCountdown = seconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCountdown <= 1) {
        timer.cancel();
        setState(() => _resendCountdown = 0);
      } else {
        setState(() => _resendCountdown--);
      }
    });
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.danger : AppColors.primaryBlue,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _maskEmail(String email) {
    final clean = email.trim();
    if (!clean.contains('@')) return clean;
    final parts = clean.split('@');
    final name = parts[0];
    final domain = parts[1];
    if (name.length <= 1) {
      return '$name***@$domain';
    }
    final maskedName = '${name[0]}***';
    return '$maskedName@$domain';
  }

  String get _otpCode => _otpControllers.map((c) => c.text.trim()).join();

  // -------------------------------------------------------------
  // STEP 1: SEND OTP
  // -------------------------------------------------------------
  Future<void> _handleSendEmail() async {
    if (_isLoading) return;
    if (!_emailFormKey.currentState!.validate()) return;

    final email = _emailController.text.trim();

    // Check if cooldown is active
    if (_resendCountdown > 0) {
      if (ForgotPasswordScreen.lastSentEmail != null &&
          ForgotPasswordScreen.lastSentEmail!.toLowerCase() ==
              email.toLowerCase() &&
          ForgotPasswordScreen.lastSentTimestamp != null &&
          DateTime.now()
                  .difference(ForgotPasswordScreen.lastSentTimestamp!)
                  .inMinutes <
              10) {
        // Skip straight to step 2 if code was already sent to same email in last 10 minutes
        setState(() => _currentStep = 2);
        _showSnackBar(
          'You can request another code in ${_resendCountdown}s. Enter the code already sent.',
        );
        return;
      }
      _showSnackBar(
        'Please wait $_resendCountdown seconds before requesting another code.',
        isError: true,
      );
      return;
    }

    DeviceUtils.hapticLight();
    setState(() {
      _isLoading = true;
      _otpError = null;
      _step1Error = null;
      _step1ErrorCode = null;
      _step1StatusCode = null;
    });

    try {
      await AuthService.sendPasswordResetOtp(email);

      if (!mounted) return;

      ForgotPasswordScreen.lastSentEmail = email;
      ForgotPasswordScreen.lastSentTimestamp = DateTime.now();

      // Reset OTP fields
      for (final c in _otpControllers) {
        c.clear();
      }
      _remainingAttempts = 5;
      _startResendTimer(60);

      setState(() {
        _isLoading = false;
        _currentStep = 2;
      });

      _showSnackBar(
        'If an account exists for this email, a ${AppConfig.otpLength}-digit code has been sent.',
      );

      // Auto-focus first OTP box
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _otpFocusNodes.isNotEmpty &&
            _otpFocusNodes[0].canRequestFocus) {
          _otpFocusNodes[0].requestFocus();
        }
      });
    } on AuthRateLimitException catch (e) {
      if (!mounted) return;
      ForgotPasswordScreen.lastSentEmail = email;
      ForgotPasswordScreen.lastSentTimestamp = DateTime.now().subtract(
        Duration(seconds: 60 - e.retryAfterSeconds.clamp(1, 60)),
      );
      _startResendTimer(e.retryAfterSeconds);
      setState(() {
        _isLoading = false;
        _step1Error = e.message;
        _step1StatusCode = e.statusCode;
        _step1ErrorCode = e.code;
      });
      _showSnackBar(e.message, isError: true);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _step1Error = e.message;
        _step1StatusCode = e.statusCode;
        _step1ErrorCode = e.code;
      });
      _showSnackBar(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _step1Error = 'No internet connection.';
      });
      _showSnackBar('No internet connection.', isError: true);
    }
  }

  // -------------------------------------------------------------
  // STEP 2: VERIFY OTP
  // -------------------------------------------------------------
  Future<void> _handleVerifyOtp() async {
    if (_isLoading) return;

    final code = _otpCode;
    if (code.length != AppConfig.otpLength) {
      setState(
        () => _otpError =
            'Please enter the complete ${AppConfig.otpLength}-digit code.',
      );
      return;
    }

    DeviceUtils.hapticLight();
    setState(() {
      _isLoading = true;
      _otpError = null;
      _otpErrorCode = null;
      _otpStatusCode = null;
    });

    final email = _emailController.text.trim();

    try {
      await AuthService.verifyPasswordResetOtp(email, code);

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _currentStep = 3;
      });
    } on AuthRateLimitException catch (e) {
      if (!mounted) return;
      _startResendTimer(e.retryAfterSeconds);
      setState(() {
        _isLoading = false;
        _otpError = e.message;
        _otpStatusCode = e.statusCode;
        _otpErrorCode = e.code;
      });
      _showSnackBar(e.message, isError: true);
    } on AuthException catch (e) {
      if (!mounted) return;
      _remainingAttempts--;

      if (_remainingAttempts <= 0) {
        // Exceeded 5 attempts: send back to Step 1
        _resendTimer?.cancel();
        setState(() {
          _isLoading = false;
          _currentStep = 1;
          _remainingAttempts = 5;
        });
        _showSnackBar(
          'Too many failed attempts. Please re-enter your email to try again.',
          isError: true,
        );
      } else {
        setState(() {
          _isLoading = false;
          _otpStatusCode = e.statusCode;
          _otpErrorCode = e.code;
          if (e.message.contains('invalid') || e.message.contains('expired')) {
            _otpError = e.message;
          } else if (e.message.contains('attempts') ||
              e.message.contains('requests')) {
            _otpError = e.message;
          } else {
            _otpError =
                'Incorrect code. $_remainingAttempts attempts remaining.';
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _otpError = 'Verification failed. Please try again.';
      });
    }
  }

  Future<void> _handleResendCode() async {
    if (_isLoading || _resendCountdown > 0) return;

    DeviceUtils.hapticLight();
    setState(() {
      _isLoading = true;
      _otpError = null;
      _otpErrorCode = null;
      _otpStatusCode = null;
    });

    final email = _emailController.text.trim();

    try {
      await AuthService.sendPasswordResetOtp(email);
      if (!mounted) return;

      ForgotPasswordScreen.lastSentEmail = email;
      ForgotPasswordScreen.lastSentTimestamp = DateTime.now();

      for (final c in _otpControllers) {
        c.clear();
      }
      _startResendTimer(60);
      setState(() => _isLoading = false);

      _showSnackBar(
        'A new ${AppConfig.otpLength}-digit code has been sent.',
      );
    } on AuthRateLimitException catch (e) {
      if (!mounted) return;
      ForgotPasswordScreen.lastSentEmail = email;
      ForgotPasswordScreen.lastSentTimestamp = DateTime.now().subtract(
        Duration(seconds: 60 - e.retryAfterSeconds.clamp(1, 60)),
      );
      _startResendTimer(e.retryAfterSeconds);
      setState(() {
        _isLoading = false;
        _otpError = e.message;
        _otpStatusCode = e.statusCode;
        _otpErrorCode = e.code;
      });
      _showSnackBar(e.message, isError: true);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _otpError = e.message;
        _otpStatusCode = e.statusCode;
        _otpErrorCode = e.code;
      });
      _showSnackBar(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackBar('Failed to resend code. Please try again.', isError: true);
    }
  }

  // -------------------------------------------------------------
  // STEP 3: SET NEW PASSWORD
  // -------------------------------------------------------------
  Future<void> _handleUpdatePassword() async {
    if (_isLoading) return;
    if (!_passwordFormKey.currentState!.validate()) return;

    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (newPassword != confirmPassword) {
      _showSnackBar('Passwords do not match.', isError: true);
      return;
    }

    DeviceUtils.hapticLight();
    setState(() => _isLoading = true);

    try {
      await AuthService.updatePasswordAfterOtp(newPassword);

      if (!mounted) return;
      setState(() => _isLoading = false);

      DeviceUtils.hapticSuccess();

      // Clear static cooldown tracking since password reset is complete
      ForgotPasswordScreen.lastSentEmail = null;
      ForgotPasswordScreen.lastSentTimestamp = null;

      // Show success dialog
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.darkCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: AppColors.success.withValues(alpha: 0.3),
            ),
          ),
          icon: const Icon(
            Icons.check_circle_rounded,
            color: AppColors.success,
            size: 48,
          ),
          title: const Text(
            'Password Reset Successful',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
            textAlign: TextAlign.center,
          ),
          content: Text(
            'Your password has been securely updated. Please sign in with your new password.',
            style: TextStyle(
              color: AppColors.textMutedDark,
              fontSize: 13,
            ),
            textAlign: TextAlign.center,
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                Navigator.of(ctx).pop();
              },
              child: const Text(
                'Back to Sign In',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );

      if (!mounted) return;
      // Pop back to LoginScreen and return email so it stays prefilled
      Navigator.of(context).pop(_emailController.text.trim());
    } on AuthRateLimitException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackBar(e.message, isError: true);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackBar(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackBar('Failed to update password. Please try again.', isError: true);
    }
  }

  void _onBackTapped() {
    if (_currentStep == 3) {
      setState(() => _currentStep = 2);
    } else if (_currentStep == 2) {
      setState(() => _currentStep = 1);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: _onBackTapped,
          tooltip: 'Back',
        ),
        title: Text(
          _currentStep == 1
              ? 'Reset Password'
              : _currentStep == 2
                  ? 'Verify Code'
                  : 'New Password',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 16.0,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: FamilyCareLogo(size: 68)),
                  const SizedBox(height: 20),

                  // Progress Steps Pill
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildStepIndicator(step: 1, label: 'Email'),
                      _buildStepDivider(isActive: _currentStep >= 2),
                      _buildStepIndicator(step: 2, label: 'Code'),
                      _buildStepDivider(isActive: _currentStep >= 3),
                      _buildStepIndicator(step: 3, label: 'New Password'),
                    ],
                  ),
                  const SizedBox(height: 28),

                  // Body according to step
                  if (_currentStep == 1) _buildStep1Email(),
                  if (_currentStep == 2) _buildStep2Otp(),
                  if (_currentStep == 3) _buildStep3NewPassword(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepIndicator({required int step, required String label}) {
    final isActive = _currentStep == step;
    final isDone = _currentStep > step;

    Color bg;
    Color fg;
    if (isDone) {
      bg = AppColors.success;
      fg = Colors.white;
    } else if (isActive) {
      bg = AppColors.primaryBlue;
      fg = Colors.white;
    } else {
      bg = Colors.white12;
      fg = Colors.white54;
    }

    return Column(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: isDone
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : Text(
                    '$step',
                    style: TextStyle(
                      color: fg,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: isActive ? Colors.white : Colors.white54,
            fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ],
    );
  }

  Widget _buildStepDivider({required bool isActive}) {
    return Container(
      width: 36,
      height: 2,
      margin: const EdgeInsets.only(bottom: 16, left: 4, right: 4),
      color: isActive ? AppColors.primaryBlue : Colors.white12,
    );
  }

  // -------------------------------------------------------------
  // STEP 1 WIDGET
  // -------------------------------------------------------------
  Widget _buildStep1Email() {
    return Form(
      key: _emailFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Forgot Your Password?',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Enter your registered email address. We will send you a ${AppConfig.otpLength}-digit verification code to reset your account credentials.',
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textMutedDark,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),

          // Email input
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: _isLoading ? null : (_) => _handleSendEmail(),
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'Email Address',
              labelStyle: const TextStyle(color: Colors.white70),
              prefixIcon: const Icon(
                Icons.email_outlined,
                color: Colors.white60,
              ),
              filled: true,
              fillColor: AppColors.darkCard,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Colors.white12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Colors.white12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.primaryBlue, width: 2),
              ),
            ),
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return 'Email is required';
              }
              if (!val.contains('@') || !val.contains('.')) {
                return 'Please enter a valid email address';
              }
              return null;
            },
          ),
          const SizedBox(height: 24),

          // Send Code Button
          SizedBox(
            height: 50,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: (_isLoading || _resendCountdown > 0)
                  ? null
                  : _handleSendEmail,
              child: _isLoading
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Sending...',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _resendCountdown > 0
                            ? 'You can request another code in ${_resendCountdown}s'
                            : 'Send Verification Code',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
            ),
          ),

          // Error message if any on Step 1
          if (_step1Error != null) ...[
            const SizedBox(height: 12),
            Text(
              _step1Error!,
              style: const TextStyle(
                color: AppColors.danger,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            if (kDebugMode &&
                (_step1StatusCode != null || _step1ErrorCode != null)) ...[
              const SizedBox(height: 4),
              Text(
                'Debug: [${_step1StatusCode ?? 'N/A'}] ${_step1ErrorCode ?? ''}',
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],

          // Quick jump to Step 2 if code was sent within 10 minutes
          if (ForgotPasswordScreen.lastSentEmail != null &&
              ForgotPasswordScreen.lastSentTimestamp != null &&
              DateTime.now()
                      .difference(ForgotPasswordScreen.lastSentTimestamp!)
                      .inMinutes <
                  10) ...[
            const SizedBox(height: 14),
            Center(
              child: TextButton(
                onPressed: _isLoading
                    ? null
                    : () {
                        _emailController.text =
                            ForgotPasswordScreen.lastSentEmail!;
                        setState(() => _currentStep = 2);
                      },
                child: const Text(
                  'Already requested a code? Enter it here',
                  style: TextStyle(
                    color: AppColors.secondaryTeal,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // STEP 2 WIDGET
  // -------------------------------------------------------------
  Widget _buildStep2Otp() {
    final masked = _maskEmail(_emailController.text);
    final count = AppConfig.otpLength;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Enter Verification Code',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'We sent a $count-digit code to $masked. Enter the code below to proceed.',
          style: TextStyle(
            fontSize: 13,
            color: AppColors.textMutedDark,
            height: 1.4,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),

        // OTP Box Row with auto-advance and paste
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(count, (index) {
            final boxWidth = (320.0 / count).clamp(38.0, 48.0);
            return SizedBox(
              width: boxWidth,
              height: 54,
              child: TextFormField(
                controller: _otpControllers[index],
                focusNode: _otpFocusNodes[index],
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(count),
                ],
                decoration: InputDecoration(
                  counterText: '',
                  filled: true,
                  fillColor: AppColors.darkCard,
                  contentPadding: EdgeInsets.zero,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.white12),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: _otpError != null ? AppColors.danger : Colors.white12,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppColors.primaryBlue,
                      width: 2,
                    ),
                  ),
                ),
                onChanged: (value) {
                  // Handle pasting full OTP code into any box
                  if (value.length > 1) {
                    final clean = value.replaceAll(RegExp(r'\D'), '');
                    for (int i = 0; i < count; i++) {
                      if (i < clean.length) {
                        _otpControllers[i].text = clean[i];
                      }
                    }
                    if (clean.length >= count) {
                      _otpFocusNodes[count - 1].requestFocus();
                      _handleVerifyOtp();
                    } else if (clean.isNotEmpty) {
                      _otpFocusNodes[clean.length.clamp(0, count - 1)].requestFocus();
                    }
                    return;
                  }

                  if (value.isNotEmpty) {
                    if (index < count - 1) {
                      _otpFocusNodes[index + 1].requestFocus();
                    } else {
                      _otpFocusNodes[index].unfocus();
                      if (_otpCode.length == count) {
                        _handleVerifyOtp();
                      }
                    }
                  } else {
                    if (index > 0) {
                      _otpFocusNodes[index - 1].requestFocus();
                    }
                  }
                },
              ),
            );
          }),
        ),

        // Error message if any
        if (_otpError != null) ...[
          const SizedBox(height: 12),
          Text(
            _otpError!,
            style: const TextStyle(
              color: AppColors.danger,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
          if (kDebugMode &&
              (_otpStatusCode != null || _otpErrorCode != null)) ...[
            const SizedBox(height: 4),
            Text(
              'Debug: [${_otpStatusCode ?? 'N/A'}] ${_otpErrorCode ?? ''}',
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 11,
                fontFamily: 'monospace',
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],

        // Spam folder hint
        const SizedBox(height: 14),
        Text(
          "Didn't get the email? Check your spam folder.",
          style: TextStyle(
            fontSize: 12,
            color: AppColors.textMutedDark,
          ),
          textAlign: TextAlign.center,
        ),

        // Debug hint for local/SMTP password reset delivery
        if (kDebugMode) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.primaryBlue.withValues(alpha: 0.3),
              ),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: AppColors.secondaryTeal,
                  size: 18,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Enter the 6-digit verification code sent to your email by the FamilyCare backend server.",
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 20),

        // Resend row with timer
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              "Didn't receive code? ",
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textMutedDark,
              ),
            ),
            TextButton(
              onPressed: _resendCountdown > 0 || _isLoading
                  ? null
                  : _handleResendCode,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                _resendCountdown > 0
                    ? 'Resend in ${_resendCountdown}s'
                    : 'Resend code',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: _resendCountdown > 0
                      ? Colors.white38
                      : AppColors.secondaryTeal,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 24),

        // Verify Button
        SizedBox(
          height: 50,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: _isLoading ? null : _handleVerifyOtp,
            child: _isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Verify Code',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------
  // STEP 3 WIDGET
  // -------------------------------------------------------------
  Widget _buildStep3NewPassword() {
    return Form(
      key: _passwordFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Create New Password',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Set a strong password for your FamilyCare account with at least 8 characters, an uppercase letter, and a number.',
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textMutedDark,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),

          // New Password Field
          TextFormField(
            controller: _newPasswordController,
            obscureText: _obscureNewPassword,
            style: const TextStyle(color: Colors.white),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'New Password',
              labelStyle: const TextStyle(color: Colors.white70),
              prefixIcon: const Icon(
                Icons.lock_outline_rounded,
                color: Colors.white60,
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureNewPassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: Colors.white60,
                ),
                onPressed: () =>
                    setState(() => _obscureNewPassword = !_obscureNewPassword),
              ),
              filled: true,
              fillColor: AppColors.darkCard,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Colors.white12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Colors.white12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.primaryBlue, width: 2),
              ),
            ),
            validator: PasswordValidatorHelper.validatePassword,
          ),

          // Shared Password Strength Indicator
          PasswordStrengthMeter(password: _newPasswordController.text),
          const SizedBox(height: 16),

          // Confirm Password Field
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: _obscureConfirmPassword,
            style: const TextStyle(color: Colors.white),
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _handleUpdatePassword(),
            decoration: InputDecoration(
              labelText: 'Confirm New Password',
              labelStyle: const TextStyle(color: Colors.white70),
              prefixIcon: const Icon(
                Icons.lock_reset_rounded,
                color: Colors.white60,
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirmPassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: Colors.white60,
                ),
                onPressed: () => setState(
                  () => _obscureConfirmPassword = !_obscureConfirmPassword,
                ),
              ),
              filled: true,
              fillColor: AppColors.darkCard,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Colors.white12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Colors.white12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.primaryBlue, width: 2),
              ),
            ),
            validator: (val) {
              if (val == null || val.isEmpty) {
                return 'Please confirm your new password';
              }
              if (val != _newPasswordController.text) {
                return 'Passwords do not match';
              }
              return null;
            },
          ),
          const SizedBox(height: 24),

          // Submit Update Password Button
          SizedBox(
            height: 50,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _isLoading ? null : _handleUpdatePassword,
              child: _isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Update Password & Sign In',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
