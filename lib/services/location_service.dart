import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

enum LocationStatus {
  success,
  serviceDisabled,
  permissionDenied,
  permissionPermanentlyDenied,
  timeout,
  error,
}

class LocationResult {
  final LocationStatus status;
  final double? latitude;
  final double? longitude;
  final String? errorMessage;
  final bool isLastKnownFallback;

  const LocationResult({
    required this.status,
    this.latitude,
    this.longitude,
    this.errorMessage,
    this.isLastKnownFallback = false,
  });

  bool get isSuccess =>
      status == LocationStatus.success &&
      latitude != null &&
      longitude != null &&
      !latitude!.isNaN &&
      !longitude!.isNaN &&
      !(latitude == 0.0 && longitude == 0.0);

  String get mapsUrl =>
      isSuccess ? LocationService.mapsLink(latitude!, longitude!) : '';

  String get coordinatesString => isSuccess
      ? '${latitude!.toStringAsFixed(4)}°, ${longitude!.toStringAsFixed(4)}°${isLastKnownFallback ? " (approx)" : ""}'
      : 'Location unavailable';
}

class LocationService {
  static LocationResult _lastCachedLocation =
      const LocationResult(status: LocationStatus.error);

  /// Most recently retrieved location result (cached in-memory)
  static LocationResult get lastCachedLocation => _lastCachedLocation;

  static String mapsLink(double lat, double lng) =>
      'https://maps.google.com/?q=$lat,$lng';

  /// Retrieves current high-accuracy GPS location with last-known fallback
  static Future<LocationResult> getCurrentLocation({
    Duration timeout = const Duration(seconds: 8),
    bool allowLastKnownFallback = true,
  }) async {
    final result = await _fetchLocation(
      timeout: timeout,
      allowLastKnownFallback: allowLastKnownFallback,
    );
    if (result.isSuccess) {
      _lastCachedLocation = result;
    }
    return result;
  }

  static Future<LocationResult> _fetchLocation({
    required Duration timeout,
    required bool allowLastKnownFallback,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationResult(
          status: LocationStatus.serviceDisabled,
          errorMessage: 'Location services are disabled on your device.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return const LocationResult(
            status: LocationStatus.permissionDenied,
            errorMessage: 'Location permission was denied.',
          );
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationResult(
          status: LocationStatus.permissionPermanentlyDenied,
          errorMessage:
              'Location permissions are permanently denied. Please enable them in system settings.',
        );
      }

      try {
        final position = await Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: timeout,
          ),
        );

        if (_isValidCoordinate(position.latitude, position.longitude)) {
          return LocationResult(
            status: LocationStatus.success,
            latitude: position.latitude,
            longitude: position.longitude,
          );
        }
      } on TimeoutException {
        debugPrint('LocationService: GPS acquisition timed out');
      } catch (e) {
        debugPrint('LocationService: error acquiring current position: $e');
      }

      // Fallback: Check last known position if current fix timed out or was empty
      if (allowLastKnownFallback) {
        try {
          final lastKnown = await Geolocator.getLastKnownPosition();
          if (lastKnown != null &&
              _isValidCoordinate(lastKnown.latitude, lastKnown.longitude)) {
            return LocationResult(
              status: LocationStatus.success,
              latitude: lastKnown.latitude,
              longitude: lastKnown.longitude,
              isLastKnownFallback: true,
            );
          }
        } catch (e) {
          debugPrint('LocationService: last known position check error: $e');
        }
      }

      return const LocationResult(
        status: LocationStatus.timeout,
        errorMessage: 'Location request timed out after acquisition window.',
      );
    } catch (e) {
      return LocationResult(
        status: LocationStatus.error,
        errorMessage: e.toString(),
      );
    }
  }

  /// Attempts to get location with retries
  static Future<LocationResult> getCurrentLocationWithRetry({
    int maxRetries = 2,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    LocationResult result = const LocationResult(status: LocationStatus.error);
    for (int attempt = 0; attempt <= maxRetries; attempt++) {
      result = await getCurrentLocation(timeout: timeout);
      if (result.isSuccess) {
        return result;
      }
      if (result.status == LocationStatus.permissionPermanentlyDenied ||
          result.status == LocationStatus.serviceDisabled) {
        break; // Do not retry if disabled or permanently denied
      }
      if (attempt < maxRetries) {
        await Future.delayed(const Duration(milliseconds: 500));
      }
    }
    return result;
  }

  /// Opens device system location settings
  static Future<bool> openLocationSettings() async {
    try {
      return await Geolocator.openLocationSettings();
    } catch (e) {
      debugPrint('LocationService.openLocationSettings: $e');
      return false;
    }
  }

  /// Opens app settings for permissions
  static Future<bool> openAppSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (e) {
      debugPrint('LocationService.openAppSettings: $e');
      return false;
    }
  }

  static bool _isValidCoordinate(double? lat, double? lng) {
    if (lat == null || lng == null) return false;
    if (lat.isNaN || lng.isNaN) return false;
    if (lat == 0.0 && lng == 0.0) return false;
    if (lat < -90.0 || lat > 90.0) return false;
    if (lng < -180.0 || lng > 180.0) return false;
    return true;
  }
}
