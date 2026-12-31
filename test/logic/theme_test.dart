import 'package:adaptive_planner/providers/theme_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('dark mode is remembered the next time the app starts', () async {
    SharedPreferences.setMockInitialValues({});
    final first = ThemeProvider();
    await first.ready;
    await first.toggleTheme(true);

    final next = ThemeProvider();
    await next.ready;
    expect(next.isDarkMode, isTrue);
  });

  test('a choice made while the saved one loads is kept', () async {
    SharedPreferences.setMockInitialValues({'darkMode': true});
    final theme = ThemeProvider();
    final saved = theme.toggleTheme(false);
    await theme.ready;
    await saved;
    expect(theme.isDarkMode, isFalse);
  });
}
