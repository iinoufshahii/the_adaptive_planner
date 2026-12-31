import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Provider class managing application-wide theme state using Provider pattern.
///
/// Manages light/dark mode toggle and notifies listeners of theme changes for real-time UI updates.
///
/// Usage:
/// ```dart
/// final themeProvider = Provider.of<ThemeProvider>(context);
/// themeProvider.toggleTheme(true); // Switch to dark mode
/// bool isDark = themeProvider.isDarkMode;
/// ```
class ThemeProvider with ChangeNotifier {
  /// Internal state variable: stores current theme mode (light or dark)
  ThemeMode _themeMode = ThemeMode.light;

  static const _darkModeKey = 'darkMode';
  bool _chosen = false;

  /// Completes once the choice saved on this device has been read.
  late final Future<void> ready = _load();

  ThemeProvider() {
    ready;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // A choice made while this was loading wins over the saved one.
      if (_chosen || prefs.getBool(_darkModeKey) != true) return;
      _themeMode = ThemeMode.dark;
      notifyListeners();
    } catch (e) {
      debugPrint('Could not read the saved theme: $e');
    }
  }

  /// Getter: returns current theme mode for consumption by widgets
  ThemeMode get themeMode => _themeMode;

  /// Getter: convenience method to check if currently in dark mode
  bool get isDarkMode => _themeMode == ThemeMode.dark;

  /// Method: toggles between light and dark themes and notifies all listening widgets.
  ///
  /// Parameters:
  /// - [isOn]: true switches to dark mode, false switches to light mode
  ///
  /// Effects:
  /// - Updates internal [_themeMode] state
  /// - Calls [notifyListeners()] to trigger rebuild of all widgets listening to this provider
  /// - Saves the choice on this device for the next start
  Future<void> toggleTheme(bool isOn) async {
    _chosen = true;
    _themeMode = isOn ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_darkModeKey, isOn);
    } catch (e) {
      debugPrint('Could not save the theme: $e');
    }
  }
}
