import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  static const String _keyMedicineAlarms = 'fc_setting_medicine_alarms';
  static const String _keySoundHaptics = 'fc_setting_sound_haptics';

  static final ValueNotifier<bool> medicineAlarmsNotifier = ValueNotifier<bool>(
    true,
  );
  static final ValueNotifier<bool> soundHapticsNotifier = ValueNotifier<bool>(
    true,
  );

  static bool get medicineAlarmsEnabled => medicineAlarmsNotifier.value;
  static bool get soundHapticsEnabled => soundHapticsNotifier.value;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      medicineAlarmsNotifier.value = prefs.getBool(_keyMedicineAlarms) ?? true;
      soundHapticsNotifier.value = prefs.getBool(_keySoundHaptics) ?? true;
    } catch (e) {
      debugPrint('SettingsService.init: $e');
    }
  }

  static Future<void> setMedicineAlarms(bool enabled) async {
    medicineAlarmsNotifier.value = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyMedicineAlarms, enabled);
    } catch (e) {
      debugPrint('SettingsService.setMedicineAlarms: $e');
    }
  }

  static Future<void> setSoundHaptics(bool enabled) async {
    soundHapticsNotifier.value = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keySoundHaptics, enabled);
    } catch (e) {
      debugPrint('SettingsService.setSoundHaptics: $e');
    }
  }
}
