import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPreferences extends ChangeNotifier {
  static const _keyThemeDark = 'fmv_theme_dark';
  static const _keyLanguage = 'fmv_language';

  bool _isDark = false;
  String _language = 'en';

  bool get isDark => _isDark;
  String get language => _language;
  bool get isTamil => _language == 'ta';

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isDark = prefs.getBool(_keyThemeDark) ?? false;
      _language = prefs.getString(_keyLanguage) ?? 'en';
      notifyListeners();
    } catch (_) {
      // Keep safe defaults if preferences are unavailable.
    }
  }

  Future<void> setDarkMode(bool dark) async {
    if (_isDark == dark) return;
    _isDark = dark;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyThemeDark, dark);
    } catch (_) {}
  }

  Future<void> setLanguage(String code) async {
    final normalized = code == 'ta' ? 'ta' : 'en';
    if (_language == normalized) return;
    _language = normalized;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyLanguage, normalized);
    } catch (_) {}
  }
}
