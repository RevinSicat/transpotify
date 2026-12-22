import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../common/theme/app_theme.dart';
import '../common/theme/theme_color_controller.dart';
import '../common/theme/theme_mode_controller.dart';
import '../common/utils/common_utilities.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => SettingsPageState();
}

class SettingsPageState extends ConsumerState<SettingsPage> {
  bool isColorPickerExpanded = false;

  @override
  Widget build(BuildContext context) {
    final selectedColor = ref.watch(themeSeedColorProvider);
    final selectedThemeMode = ref.watch(themeModeProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Appearance Section Title ======================================================================================
          Text(
            'Appearance',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: AppFontWeights.bold
            )
          ),
          const SizedBox(height: 16),
          // Appearance Settings ------------------------------------------------------------------
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Theme (System, Light, Dark) ------------------------------------------------------
              ListTile(
                title: Text(
                  'Theme',
                  style: theme.textTheme.titleMedium
                ),
                trailing: DropdownButtonHideUnderline(
                  child: DropdownButton<ThemeMode>(
                    value: selectedThemeMode,
                    icon: const Icon(Icons.arrow_drop_down),
                    borderRadius: BorderRadius.circular(12),
                    onChanged: (mode) {
                      if (mode != null) {
                        selectThemeMode(context, mode);
                      }
                    },
                    items: const [
                      DropdownMenuItem(
                        value: ThemeMode.system,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.brightness_auto, size: 20),
                            SizedBox(width: 8),
                            Text('System')
                          ]
                        )
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.light,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.light_mode, size: 20),
                            SizedBox(width: 8),
                            Text('Light')
                          ]
                        )
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.dark,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.dark_mode, size: 20),
                            SizedBox(width: 8),
                            Text('Dark')
                          ]
                        )
                      )
                    ]
                  )
                )
              ),
              // Appearance Color Theme -----------------------------------------------------------
              InkWell(
                key: const Key('settings_color_tile'),
                onTap: () {
                  setState(() {
                    isColorPickerExpanded = !isColorPickerExpanded;
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14
                  ),
                  child: Row(
                    children: [
                      Text(
                        'Color',
                        style: theme.textTheme.titleMedium
                      ),
                      const Spacer(),
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: selectedColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colors.outlineVariant,
                            width: 1.5
                          )
                        )
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        isColorPickerExpanded ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        color: colors.onSurfaceVariant
                      )
                    ]
                  )
                )
              ),
              // Appearance Color Selection -------------------------------------------------------
              if (isColorPickerExpanded) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Row(
                    children: [
                      for (int i = 0; i < AppTheme.colorOptions.length; i++) ...[
                        if (i > 0) const SizedBox(width: 12),
                        Semantics(
                          button: true,
                          selected: AppTheme.colorOptions[i].color == selectedColor,
                          label: '${AppTheme.colorOptions[i].name} color',
                          child: Tooltip(
                            message: AppTheme.colorOptions[i].name,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => selectColor(context, AppTheme.colorOptions[i].color),
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: AppTheme.colorOptions[i].color,
                                  shape: BoxShape.circle,
                                  border: AppTheme.colorOptions[i].color == selectedColor
                                      ? Border.all(
                                          color: colors.onSurface,
                                          width: 2.5
                                        )
                                      : null
                                ),
                                child: AppTheme.colorOptions[i].color == selectedColor
                                    ? const Icon(
                                        Icons.check,
                                        size: 18,
                                        color: Colors.white
                                      )
                                    : null
                              )
                            )
                          )
                        )
                      ]
                    ]
                  )
                )
              ]
            ]
          )
        ]
      )
    );
  }

  Future<void> selectThemeMode(BuildContext context, ThemeMode mode) async {
    try {
      await ref.read(themeModeProvider.notifier).setThemeMode(mode);
    } catch (error) {
      if (!context.mounted) return;
      CommonUtilities.showMessage(context,
          'Could not save theme preference: $error'
      );
    }
  }

  Future<void> selectColor(BuildContext context, Color color) async {
    try {
      await ref.read(themeSeedColorProvider.notifier).setSeedColor(color);
    } catch (error) {
      if (!context.mounted) return;
      CommonUtilities.showMessage(context,
          'Could not save theme preference: $error'
      );
    }
  }
}
