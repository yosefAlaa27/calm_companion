import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Continuous perceptual (HSL) gradient for the Today week-strip day circles:
/// - t = 0.00 -> #E53935 (red)
/// - t = 0.50 -> #FBC02D (yellow/amber)
/// - t = 0.75 -> #9CCC65 (light green)
/// - t = 1.00 -> #1B5E20 (dark green)
Color weekStripProgressColor(double ratio) {
  final t = ratio.clamp(0.0, 1.0);
  const c0 = Color(0xFFE53935);
  const c1 = Color(0xFFFBC02D);
  const c2 = Color(0xFF9CCC65);
  const c3 = Color(0xFF1B5E20);

  if (t <= 0.5) {
    final localT = t / 0.5;
    return HSLColor.lerp(HSLColor.fromColor(c0), HSLColor.fromColor(c1), localT)!
        .toColor();
  }
  if (t <= 0.75) {
    final localT = (t - 0.5) / 0.25;
    return HSLColor.lerp(HSLColor.fromColor(c1), HSLColor.fromColor(c2), localT)!
        .toColor();
  }
  final localT = (t - 0.75) / 0.25;
  return HSLColor.lerp(HSLColor.fromColor(c2), HSLColor.fromColor(c3), localT)!
      .toColor();
}

/// Returns the circle fill color for a day in the week strip, or `null` when
/// the day should use the plain neutral circle (future days or 0 scheduled habits).
Color? weekStripCircleColorForDay({
  required DateTime date,
  required DateTime today,
  required int scheduledCount,
  required int completedCount,
}) {
  final d = DateTime.utc(date.year, date.month, date.day);
  final t = DateTime.utc(today.year, today.month, today.day);
  if (d.isAfter(t) || scheduledCount <= 0) {
    return null;
  }
  return weekStripProgressColor(completedCount / scheduledCount);
}

/// Returns high-contrast text color (white or black) for any sampled circle fill (>= 4.5:1).
Color weekStripDayTextColor(Color background) {
  const darkText = Color(0xFF000000);
  const lightText = Color(0xFFFFFFFF);
  final bgLum = background.computeLuminance();
  final darkContrast =
      (math.max(bgLum, darkText.computeLuminance()) + 0.05) /
      (math.min(bgLum, darkText.computeLuminance()) + 0.05);
  final lightContrast =
      (math.max(bgLum, lightText.computeLuminance()) + 0.05) /
      (math.min(bgLum, lightText.computeLuminance()) + 0.05);
  return darkContrast >= lightContrast ? darkText : lightText;
}
