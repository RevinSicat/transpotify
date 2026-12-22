import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'src/common/theme/app_theme.dart';
import 'src/common/theme/theme_color_controller.dart';
import 'src/common/theme/theme_mode_controller.dart';
import 'src/core/navigation/app_router.dart';
import 'src/core/notifications/active_commute_notification_service.dart';
import 'src/features/transit/controllers/active_transit_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final initialSeedColor = Color(
    preferences.getInt(AppTheme.seedColorPreferenceKey) ??
        AppTheme.defaultSeedColor.toARGB32()
  );
  final initialThemeMode = AppTheme.parseThemeMode(
    preferences.getString(AppTheme.themeModePreferenceKey)
  );

  final notificationService = ActiveCommuteNotificationService();
  await notificationService.initialize();
  unawaited(notificationService.requestPermissions());

  runApp(
    ProviderScope(
      overrides: [
        themeSeedColorProvider.overrideWith(
          () => ThemeSeedColorController(initialColor: initialSeedColor)
        ),
        themeModeProvider.overrideWith(
          () => ThemeModeController(initialMode: initialThemeMode)
        ),
        activeCommuteNotificationServiceProvider.overrideWithValue(
          notificationService
        )
      ],
      child: const TranspotifyApp()
    )
  );
}

class TranspotifyApp extends ConsumerWidget {
  const TranspotifyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(activeCommuteNotificationCoordinatorProvider);
    final seedColor = ref.watch(themeSeedColorProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: 'Transpotify',
      theme: AppTheme.light(seedColor),
      darkTheme: AppTheme.dark(seedColor),
      themeMode: themeMode,
      routerConfig: appRouter
    );
  }
}
