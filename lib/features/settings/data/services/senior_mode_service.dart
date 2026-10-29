import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SeniorModeService {
  static const String _keySeniorMode = 'key_senior_mode_active';
  static final ValueNotifier<bool> seniorModeNotifier = ValueNotifier<bool>(
    false,
  );

  static bool get isSeniorMode => seniorModeNotifier.value;

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool(_keySeniorMode) ?? false;
    seniorModeNotifier.value = saved;
  }

  static Future<void> setSeniorMode(bool enabled) async {
    seniorModeNotifier.value = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keySeniorMode, enabled);
  }

  static Future<void> toggle() async {
    await setSeniorMode(!seniorModeNotifier.value);
  }
}
