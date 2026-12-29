import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores the backend base URL at runtime so the same build works on an
/// emulator, the web, and a real phone without editing code.
class ApiConfig {
  static const _key = 'base_url';

  /// Web runs on the same PC, emulator reaches the host through 10.0.2.2.
  static String get defaultBaseUrl =>
      kIsWeb ? 'http://127.0.0.1:8000' : 'http://10.0.2.2:8000';

  static Future<String> get() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key) ?? defaultBaseUrl;
  }

  static Future<void> set(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, url.trim());
  }
}
