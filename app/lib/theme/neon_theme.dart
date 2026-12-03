import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../state/settings.dart';

const Color absoluteBlack = Color(0xFF000000);

/// Resolved neon palette for the current settings. Background is always
/// absolute black (§3); every accent is user-configurable.
class Neon {
  final Settings s;
  final double rainbowPhase; // 0..1, animated when rainbow mode is on
  const Neon(this.s, {this.rainbowPhase = 0});

  Color _bright(int argb) {
    final c = Color(argb);
    final f = s.brightness.clamp(0.3, 1.0);
    return Color.fromARGB(
        255, (c.r * 255 * f).round(), (c.g * 255 * f).round(), (c.b * 255 * f).round());
  }

  Color of(ColorKey k) {
    if (s.rainbow && (k == ColorKey.borders || k == ColorKey.railwayLines || k == ColorKey.statusBar)) {
      return HSVColor.fromAHSV(1, (rainbowPhase * 360) % 360, 1, s.brightness).toColor();
    }
    return _bright(s.color(k));
  }

  Color status(DataStatus st) => _bright(s.statusColor(st));

  Color get border => of(ColorKey.borders);
  Color get text => _bright(0xFFFFFFFF);
  Color get dim => const Color(0xFF9E9E9E);
  double get borderWidth => s.borderWidth;
  double get scale => s.size.scale;

  List<BoxShadow> glow(Color c, {double strength = 1}) {
    final g = s.glow * strength;
    if (g <= 0.01) return const [];
    return [
      BoxShadow(color: c.withAlpha((110 * g).round().clamp(0, 255)), blurRadius: 10 * g, spreadRadius: 0.5 * g),
    ];
  }

  Duration anim(int baseMs) =>
      Duration(milliseconds: s.animation <= 0.01 ? 0 : (baseMs * (1.4 - s.animation)).round());

  BoxDecoration box({Color? color, double radius = 14, bool selected = false, double glowStrength = 1}) {
    final c = color ?? (selected ? of(ColorKey.selected) : border);
    return BoxDecoration(
      color: absoluteBlack,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: c, width: borderWidth * (selected ? 1.6 : 1)),
      boxShadow: glow(c, strength: glowStrength),
    );
  }
}

ThemeData buildTheme(Neon n) {
  final accent = n.of(ColorKey.buttons);
  final txt = n.of(ColorKey.menuText);
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: absoluteBlack,
    canvasColor: absoluteBlack,
    colorScheme: ColorScheme.dark(
      surface: absoluteBlack,
      primary: accent,
      secondary: n.of(ColorKey.selected),
      onPrimary: absoluteBlack,
      onSurface: txt,
      error: n.status(DataStatus.cancelled),
    ),
  );
  final scale = n.scale;
  TextStyle? sc(TextStyle? t) => t?.copyWith(fontSize: (t.fontSize ?? 14) * scale, color: txt);
  final tt = base.textTheme;
  final outline = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: n.border, width: n.borderWidth),
  );
  return base.copyWith(
    textTheme: tt.copyWith(
      displayLarge: sc(tt.displayLarge),
      headlineMedium: sc(tt.headlineMedium),
      headlineSmall: sc(tt.headlineSmall),
      titleLarge: sc(tt.titleLarge),
      titleMedium: sc(tt.titleMedium),
      titleSmall: sc(tt.titleSmall),
      bodyLarge: sc(tt.bodyLarge),
      bodyMedium: sc(tt.bodyMedium),
      bodySmall: sc(tt.bodySmall)?.copyWith(color: n.dim),
      labelLarge: sc(tt.labelLarge),
      labelMedium: sc(tt.labelMedium),
      labelSmall: sc(tt.labelSmall),
    ),
    iconTheme: IconThemeData(color: n.of(ColorKey.menuIcons), size: 24 * scale),
    appBarTheme: AppBarTheme(
      backgroundColor: absoluteBlack,
      foregroundColor: txt,
      elevation: 0,
      shape: Border(bottom: BorderSide(color: n.border, width: n.borderWidth)),
    ),
    dividerTheme: DividerThemeData(color: n.border.withAlpha(90), thickness: 0.8),
    inputDecorationTheme: InputDecorationTheme(
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(borderSide: BorderSide(color: n.of(ColorKey.selected), width: n.borderWidth * 1.6)),
      labelStyle: TextStyle(color: n.dim),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: absoluteBlack,
        textStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 15 * scale),
        minimumSize: Size(48 * scale, 44 * scale),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: accent,
        side: BorderSide(color: accent, width: n.borderWidth),
        minimumSize: Size(48 * scale, 44 * scale),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: absoluteBlack,
      selectedColor: n.of(ColorKey.selected).withAlpha(60),
      side: BorderSide(color: n.border, width: n.borderWidth * 0.8),
      labelStyle: TextStyle(color: txt, fontSize: 13 * scale),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStatePropertyAll(accent),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? accent.withAlpha(90) : const Color(0xFF222222)),
    ),
    sliderTheme: SliderThemeData(activeTrackColor: accent, thumbColor: accent, inactiveTrackColor: const Color(0xFF333333)),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: absoluteBlack,
      indicatorColor: n.of(ColorKey.selected).withAlpha(50),
      iconTheme: WidgetStatePropertyAll(IconThemeData(color: n.of(ColorKey.menuIcons))),
      labelTextStyle: WidgetStatePropertyAll(TextStyle(color: txt, fontSize: 11 * math.min(scale, 1.3))),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: absoluteBlack,
      indicatorColor: n.of(ColorKey.selected).withAlpha(50),
      selectedIconTheme: IconThemeData(color: n.of(ColorKey.selected)),
      unselectedIconTheme: IconThemeData(color: n.of(ColorKey.menuIcons)),
      selectedLabelTextStyle: TextStyle(color: n.of(ColorKey.selected)),
      unselectedLabelTextStyle: TextStyle(color: txt),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: absoluteBlack,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16), side: BorderSide(color: n.border, width: n.borderWidth)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: absoluteBlack,
      shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          side: BorderSide(color: n.border, width: n.borderWidth)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: absoluteBlack,
      contentTextStyle: TextStyle(color: txt),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12), side: BorderSide(color: n.of(ColorKey.notifications))),
      behavior: SnackBarBehavior.floating,
    ),
    pageTransitionsTheme: n.s.animation < 0.05
        ? const PageTransitionsTheme(builders: {
            TargetPlatform.android: _NoTransition(),
            TargetPlatform.iOS: _NoTransition(),
            TargetPlatform.windows: _NoTransition(),
          })
        : const PageTransitionsTheme(builders: {
            TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
            TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          }),
  );
}

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation, Widget child) =>
      child;
}

/// Status → icon (never colour alone, §23).
IconData statusIcon(DataStatus s) => switch (s) {
      DataStatus.live => Icons.sensors,
      DataStatus.scheduled => Icons.schedule,
      DataStatus.delayed => Icons.hourglass_bottom,
      DataStatus.cancelled => Icons.cancel_outlined,
      DataStatus.estimated => Icons.calculate_outlined,
      DataStatus.offline => Icons.cloud_off,
      DataStatus.outdated => Icons.history,
      DataStatus.unavailable => Icons.help_outline,
      DataStatus.suspended => Icons.block,
    };
