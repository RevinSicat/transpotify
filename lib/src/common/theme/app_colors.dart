import 'package:flutter/material.dart';

abstract final class AppColors {
  static Color transportModeColor(String mode, ColorScheme colors) {
    return switch (mode.trim().toLowerCase()) {
      'walk' => colors.primary,
      'bus' => colors.secondary,
      'train' => colors.tertiary,
      'minibus' => colors.primaryContainer,
      'car' => colors.secondaryContainer,
      'motorcycle' => colors.error,
      'bike' => colors.tertiaryContainer,
      _ => colors.outline
    };
  }

  static IconData transportModeIcon(String mode) {
    return switch (mode.trim().toLowerCase()) {
      'walk' => Icons.directions_walk,
      'bus' => Icons.directions_bus,
      'train' => Icons.train,
      'minibus' => Icons.directions_bus,
      'car' => Icons.directions_car,
      'motorcycle' => Icons.two_wheeler,
      'bike' => Icons.directions_bike,
      _ => Icons.directions_transit,
    };
  }
}
