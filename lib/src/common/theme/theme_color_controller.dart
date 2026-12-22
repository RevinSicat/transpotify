import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';

final themeSeedColorProvider =
    NotifierProvider<ThemeSeedColorController, Color>(
      ThemeSeedColorController.new,
    );

class ThemeSeedColorController extends Notifier<Color> {
  ThemeSeedColorController({this.initialColor});

  final Color? initialColor;

  @override
  Color build() => initialColor ?? AppTheme.defaultSeedColor;

  Future<void> setSeedColor(Color color) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setInt(
      AppTheme.seedColorPreferenceKey,
      color.toARGB32(),
    );
    if (!saved) {
      throw StateError('The selected theme color could not be saved.');
    }
    state = color;
  }
}
