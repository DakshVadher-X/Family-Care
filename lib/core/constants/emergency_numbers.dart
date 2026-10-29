import 'dart:ui';

/// Emergency numbers mapped by ISO country code.
/// // TODO(audit): verify these numbers before release with local emergency authorities.
class EmergencyNumbers {
  final String generalEmergency;
  final String ambulance;
  final String? poisonControl;
  final String regionName;

  const EmergencyNumbers({
    required this.generalEmergency,
    required this.ambulance,
    this.poisonControl,
    required this.regionName,
  });

  static const EmergencyNumbers india = EmergencyNumbers(
    generalEmergency: '112',
    ambulance: '108',
    poisonControl:
        null, // No single universal toll-free number - omitted to avoid inventing numbers
    regionName: 'India',
  );

  static const EmergencyNumbers unitedStates = EmergencyNumbers(
    generalEmergency: '911',
    ambulance: '911',
    poisonControl: '+1 (800) 222-1222',
    regionName: 'United States',
  );

  static const EmergencyNumbers defaultFallback = EmergencyNumbers(
    generalEmergency: '112',
    ambulance: '112',
    poisonControl: null,
    regionName: 'International (112 Standard)',
  );

  /// Resolves emergency contact numbers based on device locale country code.
  static EmergencyNumbers get current {
    final code = PlatformDispatcher.instance.locale.countryCode?.toUpperCase();
    if (code == 'IN') return india;
    if (code == 'US') return unitedStates;
    return defaultFallback;
  }
}
