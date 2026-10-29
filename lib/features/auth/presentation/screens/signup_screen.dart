import 'package:flutter/material.dart';
import 'package:familycare/screens/login_screen.dart';

/// Legacy screen entrypoint redirected to the canonical server-verified auth flow.
class SignUpScreen extends StatelessWidget {
  const SignUpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const LoginScreen(initialIsSignUp: true);
  }
}
