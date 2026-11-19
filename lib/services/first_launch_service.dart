import 'package:shared_preferences/shared_preferences.dart';

class FirstLaunchService {
  FirstLaunchService._();

  static const String _introSeenKey = 'intro_seen_v1';

  /// True once the user has finished the welcome carousel.
  static Future<bool> hasSeenIntro() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_introSeenKey) ?? false;
    } catch (_) {
      return true;
    }
  }

  static Future<void> markIntroSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_introSeenKey, true);
    } catch (_) {}
  }
}