import 'package:flutter/material.dart';

/// Built for the end of a shift: a cook by the bin, phone in one hand.
/// Large type, large tap targets, strong contrast.
class AppTheme {
  AppTheme._();

  /// The one accent colour, also in docs/assets/accent.css.
  static const Color accent = Color(0xFF3F6212);

  static const double tapTarget = 52;

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    const radius = BorderRadius.all(Radius.circular(12));
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: base.textTheme.copyWith(
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 17),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 16),
        labelLarge: base.textTheme.labelLarge?.copyWith(fontSize: 16),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, tapTarget),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, tapTarget),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        border: const OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// How serious a finding is, as a colour pair that reads in both themes.
enum Tone { bad, warn, ok, info }

extension ToneColors on Tone {
  Color background(ColorScheme s) => switch (this) {
    Tone.bad => s.errorContainer,
    Tone.warn => s.tertiaryContainer,
    Tone.ok => s.secondaryContainer,
    Tone.info => s.surfaceContainerHighest,
  };
  Color foreground(ColorScheme s) => switch (this) {
    Tone.bad => s.onErrorContainer,
    Tone.warn => s.onTertiaryContainer,
    Tone.ok => s.onSecondaryContainer,
    Tone.info => s.onSurface,
  };
  IconData get icon => switch (this) {
    Tone.bad => Icons.block,
    Tone.warn => Icons.warning_amber_rounded,
    Tone.ok => Icons.check_circle_outline,
    Tone.info => Icons.info_outline,
  };
}
