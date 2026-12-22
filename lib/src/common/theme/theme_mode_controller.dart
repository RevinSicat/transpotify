import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

class ThemeModeController extends Notifier<ThemeMode> {
  ThemeModeController({this.initialMode});

  final ThemeMode? initialMode;

  @override
  ThemeMode build() => initialMode ?? AppTheme.defaultThemeMode;

  Future<void> setThemeMode(ThemeMode mode) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      AppTheme.themeModePreferenceKey,
      mode.name,
    );
    if (!saved) {
      throw StateError('The selected theme mode could not be saved.');
    }
    state = mode;
  }
}
