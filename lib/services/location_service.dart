import 'dart:async';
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

  const LocationResult({
    required this.status,
    this.latitude,
    this.longitude,
    this.errorMessage,
  });

  bool get isSuccess =>
      status == LocationStatus.success && latitude != null && longitude != null;

  String get mapsUrl =>
      isSuccess ? LocationService.mapsLink(latitude!, longitude!) : '';

  String get coordinatesString => isSuccess
      ? '${latitude!.toStringAsFixed(4)}°, ${longitude!.toStringAsFixed(4)}°'
      : 'Location unavailable';
}

class LocationService {
  static String mapsLink(double lat, double lng) =>
      'https://maps.google.com/?q=$lat,$lng';

  static Future<LocationResult> getCurrentLocation() async {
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

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );

      return LocationResult(
        status: LocationStatus.success,
        latitude: position.latitude,
        longitude: position.longitude,
      );
    } on TimeoutException {
      return const LocationResult(
        status: LocationStatus.timeout,
        errorMessage: 'Location request timed out after 8 seconds.',
      );
    } catch (e) {
      return LocationResult(
        status: LocationStatus.error,
        errorMessage: e.toString(),
      );
    }
  }
}
