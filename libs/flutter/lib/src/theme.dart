import 'package:flutter/widgets.dart';

/// The colours of the Earth Metric Time face, from the shared design
/// (`apps/apple/DESIGN.md`), so that the Flutter widgets match the native apps.
///
/// One accent, [sun], used for the point and the elapsed part of the day line and for
/// nothing else, never for text. All text colours meet WCAG AA against [background].
@immutable
class EmtColors {
  /// Page: paper by day, night ink by night.
  final Color background;

  /// Cards and example boxes.
  final Color surface;

  /// Digits and stamps.
  final Color primary;

  /// The calendar line and body text.
  final Color secondary;

  /// Small labels and ticks.
  final Color tertiary;

  /// The point, and the elapsed part of the line.
  final Color sun;

  /// The rest of the line.
  final Color track;

  const EmtColors({
    required this.background,
    required this.surface,
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.sun,
    required this.track,
  });

  static const EmtColors light = EmtColors(
    background: Color(0xFFF6F2EA),
    surface: Color(0xFFFFFFFF),
    primary: Color(0xFF10182B),
    secondary: Color(0xFF4E586C),
    tertiary: Color(0xFF5F6880),
    sun: Color(0xFFAD4E08),
    track: Color(0xFFDDD6C8),
  );

  static const EmtColors dark = EmtColors(
    background: Color(0xFF0B1220),
    surface: Color(0xFF141C2E),
    primary: Color(0xFFF2EEE6),
    secondary: Color(0xFFA3ACBD),
    tertiary: Color(0xFF7C879C),
    sun: Color(0xFFFFB23E),
    track: Color(0xFF2A3550),
  );

  /// The colours for a platform brightness.
  static EmtColors of(Brightness brightness) => brightness == Brightness.dark ? dark : light;

  /// The colours a widget should use when none were passed to it: those of the nearest
  /// [EmtTheme], else those for the platform brightness.
  static EmtColors resolve(BuildContext context) =>
      EmtTheme.maybeOf(context) ?? of(MediaQuery.platformBrightnessOf(context));

  @override
  bool operator ==(Object other) =>
      other is EmtColors &&
      other.background == background &&
      other.surface == surface &&
      other.primary == primary &&
      other.secondary == secondary &&
      other.tertiary == tertiary &&
      other.sun == sun &&
      other.track == track;

  @override
  int get hashCode => Object.hash(background, surface, primary, secondary, tertiary, sun, track);
}

/// Sets the Earth Metric Time colours for every EMT widget below it, so that an app
/// whose theme does not follow the platform brightness (a forced dark theme, say) can
/// say so once:
///
/// ```dart
/// EmtTheme(colors: EmtColors.dark, child: MyApp())
/// ```
///
/// Widgets resolve colours in this order: the `colors`/`color` argument, then the
/// nearest [EmtTheme], then the platform brightness.
class EmtTheme extends InheritedWidget {
  final EmtColors colors;

  const EmtTheme({super.key, required this.colors, required super.child});

  /// The colours of the nearest [EmtTheme], or null if there is none.
  static EmtColors? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<EmtTheme>()?.colors;

  @override
  bool updateShouldNotify(EmtTheme oldWidget) => oldWidget.colors != colors;
}

/// Proportions of the face, as fractions of the digit size unless stated otherwise.
abstract final class EmtMetrics {
  /// Default digit size on a phone, logical pixels.
  static const double digitSize = 104;

  /// Diameter of the point in front of the digits.
  static const double pointDiameter = 0.15;

  /// Gap between the point and the first digit.
  static const double pointGap = 0.05;

  /// Vertical spacing between the blocks of the face.
  static const double blockSpacing = 0.12;

  /// Extra digits (the 4th and 5th) are this fraction of the digit size.
  static const double extraDigitScale = 0.5;

  /// Thickness of the day line, logical pixels.
  static const double lineThickness = 4;

  /// Diameter of the point riding above the line, logical pixels.
  static const double linePointDiameter = 12;

  /// Clear space between the line and the point above it, logical pixels.
  static const double linePointClearance = 4;

  /// Deciday ticks below the line: width, height and opacity.
  static const double tickWidth = 1;
  static const double tickHeight = 5;
  static const double tickOpacity = 0.6;

  /// A digit change is a 0.6 s ease-in-out roll.
  static const Duration digitChange = Duration(milliseconds: 600);

  /// The face is never wider than this, logical pixels.
  static const double maxWidth = 560;
}
