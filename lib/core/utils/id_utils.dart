import 'package:uuid/uuid.dart';

/// Utilities for local temporary IDs, idempotency keys, and backend numeric IDs.
class IdUtils {
  IdUtils._();

  static const Uuid _uuid = Uuid();
  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _serverNumericIdRegex = RegExp(r'^\d+$');

  /// Generates a new UUID v4 string (used for local offline IDs and idempotency keys).
  static String newUuid() => _uuid.v4();

  /// Returns true if [value] matches UUID format.
  static bool isValidUuid(String? value) {
    if (value == null || value.isEmpty) return false;
    return _uuidRegex.hasMatch(value.trim());
  }

  /// Returns true if [value] is a PostgreSQL/Spring Boot numeric identifier.
  static bool isServerId(String? value) {
    if (value == null || value.isEmpty) return false;
    return _serverNumericIdRegex.hasMatch(value.trim());
  }

  /// Returns [raw] trimmed if non-empty, otherwise generates a new local UUID.
  static String ensureId(String? raw) {
    final trimmed = raw?.trim() ?? '';
    return trimmed.isNotEmpty ? trimmed : newUuid();
  }
}
