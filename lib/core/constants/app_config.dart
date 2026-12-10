/// Application-level runtime configuration constants for FamilyCare.
class AppConfig {
  AppConfig._();

  /// Length of the password-reset OTP code issued by Spring Boot (`/api/auth/password/*`).
  static const int otpLength = 6;

  /// Optional compile-time backend override (`--dart-define=API_BASE_URL=http://192.168.1.10:8080`).
  static const String envApiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Cloud Neon Functions API URL (no local Spring Boot server required).
  static const String neonFunctionApiUrl =
      'https://br-crimson-water-bec1c3bj-api.compute.c-9.us-east-2.aws.neon.tech';
}
