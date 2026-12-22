import 'package:flutter/material.dart';

abstract final class AppFontSizes {
  static const displayLarge = 57.0;
  static const displayMedium = 45.0;
  static const displaySmall = 36.0;
  static const headlineLarge = 32.0;
  static const headlineMedium = 28.0;
  static const headlineSmall = 24.0;
  static const titleLarge = 22.0;
  static const titleMedium = 16.0;
  static const titleSmall = 14.0;
  static const bodyLarge = 16.0;
  static const bodyMedium = 14.0;
  static const bodySmall = 12.0;
  static const labelLarge = 14.0;
  static const labelMedium = 12.0;
  static const labelSmall = 11.0;
}

abstract final class AppFontWeights {
  static const regular = FontWeight.w400;
  static const medium = FontWeight.w500;
  static const semiBold = FontWeight.w600;
  static const bold = FontWeight.w700;
}

class ThemeColorOption {
  const ThemeColorOption({required this.name, required this.color});

  final String name;
  final Color color;
}

abstract final class AppTheme {
  static const defaultSeedColor = Color(0xFF00796B);
  static const defaultThemeMode = ThemeMode.system;
  static const seedColorPreferenceKey = 'theme_seed_color';
  static const themeModePreferenceKey = 'theme_mode';

  static const colorOptions = <ThemeColorOption>[
    ThemeColorOption(name: 'Teal', color: defaultSeedColor),
    ThemeColorOption(name: 'Cyan', color: Color(0xFF00838F)),
    ThemeColorOption(name: 'Sky Blue', color: Color(0xFF0277BD)),
    ThemeColorOption(name: 'Blue', color: Color(0xFF1565C0)),
    ThemeColorOption(name: 'Indigo', color: Color(0xFF283593)),
    ThemeColorOption(name: 'Purple', color: Color(0xFF6A1B9A)),
    ThemeColorOption(name: 'Violet', color: Color(0xFF7B1FA2)),
    ThemeColorOption(name: 'Pink', color: Color(0xFFAD1457)),
    ThemeColorOption(name: 'Rose', color: Color(0xFFC2185B)),
    ThemeColorOption(name: 'Red', color: Color(0xFFC62828)),
    ThemeColorOption(name: 'Coral', color: Color(0xFFE64A19)),
    ThemeColorOption(name: 'Amber', color: Color(0xFFEF6C00)),
    ThemeColorOption(name: 'Green', color: Color(0xFF2E7D32)),
    ThemeColorOption(name: 'Lime', color: Color(0xFF689F38)),
    ThemeColorOption(name: 'Slate', color: Color(0xFF455A64)),
    ThemeColorOption(name: 'Brown', color: Color(0xFF4E342E))
  ];

  static ThemeMode parseThemeMode(String? value) {
    if (value == null) {
      return defaultThemeMode;
    }
    return ThemeMode.values.firstWhere(
      (mode) => mode.name == value,
      orElse: () => defaultThemeMode
    );
  }

  static ThemeData light(Color seedColor) => build(seedColor, Brightness.light);

  static ThemeData dark(Color seedColor) => build(seedColor, Brightness.dark);

  static ThemeData build(Color seedColor,
      [Brightness brightness = Brightness.light]) {
    final colorScheme = ColorScheme.fromSeed(seedColor: seedColor,
        brightness: brightness
    );
    final textTheme = buildTextTheme(colorScheme);
    return ThemeData(
      colorScheme: colorScheme,
      textTheme: textTheme,
      useMaterial3: true,
      cardTheme: const CardThemeData(margin: EdgeInsets.zero),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colorScheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: colorScheme.onInverseSurface
        ),
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12))
        )
      )
    );
  }

  static TextTheme buildTextTheme(ColorScheme colorScheme) {
    final isDark = colorScheme.brightness == Brightness.dark;
    final typography = Typography.material2021(colorScheme: colorScheme);
    final base = isDark ? typography.white : typography.black;
    return base.copyWith(
      displayLarge: base.displayLarge?.copyWith(
        fontSize: AppFontSizes.displayLarge,
        fontWeight: AppFontWeights.regular
      ),
      displayMedium: base.displayMedium?.copyWith(
        fontSize: AppFontSizes.displayMedium,
        fontWeight: AppFontWeights.regular
      ),
      displaySmall: base.displaySmall?.copyWith(
        fontSize: AppFontSizes.displaySmall,
        fontWeight: AppFontWeights.regular
      ),
      headlineLarge: base.headlineLarge?.copyWith(
        fontSize: AppFontSizes.headlineLarge,
        fontWeight: AppFontWeights.regular
      ),
      headlineMedium: base.headlineMedium?.copyWith(
        fontSize: AppFontSizes.headlineMedium,
        fontWeight: AppFontWeights.regular
      ),
      headlineSmall: base.headlineSmall?.copyWith(
        fontSize: AppFontSizes.headlineSmall,
        fontWeight: AppFontWeights.regular
      ),
      titleLarge: base.titleLarge?.copyWith(
        fontSize: AppFontSizes.titleLarge,
        fontWeight: AppFontWeights.regular
      ),
      titleMedium: base.titleMedium?.copyWith(
        fontSize: AppFontSizes.titleMedium,
        fontWeight: AppFontWeights.medium
      ),
      titleSmall: base.titleSmall?.copyWith(
        fontSize: AppFontSizes.titleSmall,
        fontWeight: AppFontWeights.medium
      ),
      bodyLarge: base.bodyLarge?.copyWith(
        fontSize: AppFontSizes.bodyLarge,
        fontWeight: AppFontWeights.regular
      ),
      bodyMedium: base.bodyMedium?.copyWith(
        fontSize: AppFontSizes.bodyMedium,
        fontWeight: AppFontWeights.regular
      ),
      bodySmall: base.bodySmall?.copyWith(
        fontSize: AppFontSizes.bodySmall,
        fontWeight: AppFontWeights.regular
      ),
      labelLarge: base.labelLarge?.copyWith(
        fontSize: AppFontSizes.labelLarge,
        fontWeight: AppFontWeights.medium
      ),
      labelMedium: base.labelMedium?.copyWith(
        fontSize: AppFontSizes.labelMedium,
        fontWeight: AppFontWeights.medium
      ),
      labelSmall: base.labelSmall?.copyWith(
        fontSize: AppFontSizes.labelSmall,
        fontWeight: AppFontWeights.medium
      )
    );
  }
}
