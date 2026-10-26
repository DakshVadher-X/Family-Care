import 'package:familycare/services/pin_security_service.dart';

export 'package:familycare/services/pin_security_service.dart';

/// Alias and helper for Vault PIN security services.
typedef VaultPinService = PinSecurityService;

/// Service managing the 5-minute authentication gate for accessing clinical records.
class HealthRecordGateService {
  static DateTime? _lastAuthenticatedTime;

  /// Returns true if the user has authenticated within the last 5 minutes.
  static bool get isAuthenticated {
    if (_lastAuthenticatedTime == null) return false;
    final elapsed = DateTime.now().difference(_lastAuthenticatedTime!);
    return elapsed.inMinutes < 5;
  }

  /// Sets the current timestamp as the latest successful authentication.
  static void markAuthenticated() {
    _lastAuthenticatedTime = DateTime.now();
  }

  /// Clears the session authentication.
  static void resetSession() {
    _lastAuthenticatedTime = null;
  }
}
