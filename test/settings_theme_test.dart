import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transpotify/src/common/theme/app_theme.dart';
import 'package:transpotify/src/common/theme/theme_color_controller.dart';
import 'package:transpotify/src/common/theme/theme_mode_controller.dart';
import 'package:transpotify/src/pages/settings_page.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('selecting a theme color updates and persists the preference', (
    tester,
  ) async {
    final container = ProviderContainer();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SettingsPage()),
      ),
    );

    expect(find.byTooltip('Blue'), findsNothing);

    // Click the Color tile to expand color selection
    await tester.tap(find.text('Color'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Blue'), findsOneWidget);

    await tester.tap(find.byTooltip('Blue'));
    await tester.pumpAndSettle();

    final blue = AppTheme.colorOptions
        .firstWhere((option) => option.name == 'Blue')
        .color;
    expect(container.read(themeSeedColorProvider), blue);
    final preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getInt(AppTheme.seedColorPreferenceKey),
      blue.toARGB32(),
    );

    // Scroll horizontally to find and select Brown (last option)
    await tester.scrollUntilVisible(
      find.byTooltip('Brown'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Brown'));
    await tester.pumpAndSettle();

    final brown = AppTheme.colorOptions
        .firstWhere((option) => option.name == 'Brown')
        .color;
    expect(container.read(themeSeedColorProvider), brown);
    expect(
      preferences.getInt(AppTheme.seedColorPreferenceKey),
      brown.toARGB32(),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets('selecting a theme mode updates and persists the preference', (
    tester,
  ) async {
    final container = ProviderContainer();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SettingsPage()),
      ),
    );

    expect(container.read(themeModeProvider), ThemeMode.system);

    // Open dropdown
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();

    // Select Dark from dropdown
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();

    expect(container.read(themeModeProvider), ThemeMode.dark);
    final preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getString(AppTheme.themeModePreferenceKey),
      'dark',
    );

    // Open dropdown again
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    // Select Light from dropdown
    await tester.tap(find.text('Light').last);
    await tester.pumpAndSettle();

    expect(container.read(themeModeProvider), ThemeMode.light);
    expect(
      preferences.getString(AppTheme.themeModePreferenceKey),
      'light',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  test('theme color generates matching light and dark color schemes', () {
    final blue = AppTheme.colorOptions
        .firstWhere((option) => option.name == 'Blue')
        .color;

    final lightTheme = AppTheme.light(blue);
    expect(
      lightTheme.colorScheme.primary,
      ColorScheme.fromSeed(seedColor: blue, brightness: Brightness.light).primary,
    );
    expect(lightTheme.brightness, Brightness.light);
    expect(
      lightTheme.textTheme.titleLarge?.fontSize,
      AppFontSizes.titleLarge,
    );

    final darkTheme = AppTheme.dark(blue);
    expect(
      darkTheme.colorScheme.primary,
      ColorScheme.fromSeed(seedColor: blue, brightness: Brightness.dark).primary,
    );
    expect(darkTheme.brightness, Brightness.dark);
    expect(
      darkTheme.textTheme.titleLarge?.fontSize,
      AppFontSizes.titleLarge,
    );
  });

  test('parseThemeMode parses theme strings correctly', () {
    expect(AppTheme.parseThemeMode('dark'), ThemeMode.dark);
    expect(AppTheme.parseThemeMode('light'), ThemeMode.light);
    expect(AppTheme.parseThemeMode('system'), ThemeMode.system);
    expect(AppTheme.parseThemeMode(null), ThemeMode.system);
    expect(AppTheme.parseThemeMode('unknown'), ThemeMode.system);
  });
}
