import 'package:flutter/material.dart';

/// Light and dark corporate theme palette.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Color canvas;
  final Color surface;
  final Color surfaceMuted;
  final Color headerBg;
  final Color border;
  final Color textPrimary;
  final Color textMuted;
  final Color onHeader;
  final Color onHeaderMuted;
  final Color primary;
  final Color primaryContrast;
  final Color primaryWash;
  final Color primaryTextOnWash;
  final Color strongFill;
  final Color onStrongFill;

  const AppPalette({
    required this.canvas,
    required this.surface,
    required this.surfaceMuted,
    required this.headerBg,
    required this.border,
    required this.textPrimary,
    required this.textMuted,
    required this.onHeader,
    required this.onHeaderMuted,
    required this.primary,
    required this.primaryContrast,
    required this.primaryWash,
    required this.primaryTextOnWash,
    required this.strongFill,
    required this.onStrongFill,
  });

  static const light = AppPalette(
    canvas: Color(0xFFF4F5F4),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFE9ECEA),
    headerBg: Color(0xFFFFFFFF),
    border: Color(0xFFDCDFE0),
    textPrimary: Color(0xFF18181B),
    textMuted: Color(0xFF52525B),
    onHeader: Color(0xFF18181B),
    onHeaderMuted: Color(0xFF52525B),
    primary: Color(0xFF15803D),
    primaryContrast: Color(0xFF15803D),
    primaryWash: Color(0xFFDCFCE7),
    primaryTextOnWash: Color(0xFF14532D),
    strongFill: Color(0xFF15803D),
    onStrongFill: Color(0xFFFFFFFF),
  );

  static const dark = AppPalette(
    canvas: Color(0xFF000000),
    surface: Color(0xFF0C0C0E),
    surfaceMuted: Color(0xFF18181B),
    headerBg: Color(0xFF000000),
    border: Color(0xFF27272A),
    textPrimary: Color(0xFFFAFAFA),
    textMuted: Color(0xFFA1A1AA),
    onHeader: Color(0xFFFAFAFA),
    onHeaderMuted: Color(0xFFA1A1AA),
    primary: Color(0xFF15803D),
    primaryContrast: Color(0xFF4ADE80),
    primaryWash: Color(0xFF052E16),
    primaryTextOnWash: Color(0xFF86EFAC),
    strongFill: Color(0xFF15803D),
    onStrongFill: Color(0xFFFFFFFF),
  );

  @override
  AppPalette copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceMuted,
    Color? headerBg,
    Color? border,
    Color? textPrimary,
    Color? textMuted,
    Color? onHeader,
    Color? onHeaderMuted,
    Color? primary,
    Color? primaryContrast,
    Color? primaryWash,
    Color? primaryTextOnWash,
    Color? strongFill,
    Color? onStrongFill,
  }) {
    return AppPalette(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      headerBg: headerBg ?? this.headerBg,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textMuted: textMuted ?? this.textMuted,
      onHeader: onHeader ?? this.onHeader,
      onHeaderMuted: onHeaderMuted ?? this.onHeaderMuted,
      primary: primary ?? this.primary,
      primaryContrast: primaryContrast ?? this.primaryContrast,
      primaryWash: primaryWash ?? this.primaryWash,
      primaryTextOnWash: primaryTextOnWash ?? this.primaryTextOnWash,
      strongFill: strongFill ?? this.strongFill,
      onStrongFill: onStrongFill ?? this.onStrongFill,
    );
  }

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      headerBg: Color.lerp(headerBg, other.headerBg, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      onHeader: Color.lerp(onHeader, other.onHeader, t)!,
      onHeaderMuted: Color.lerp(onHeaderMuted, other.onHeaderMuted, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryContrast: Color.lerp(primaryContrast, other.primaryContrast, t)!,
      primaryWash: Color.lerp(primaryWash, other.primaryWash, t)!,
      primaryTextOnWash: Color.lerp(primaryTextOnWash, other.primaryTextOnWash, t)!,
      strongFill: Color.lerp(strongFill, other.strongFill, t)!,
      onStrongFill: Color.lerp(onStrongFill, other.onStrongFill, t)!,
    );
  }
}

extension ThemePaletteX on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ??
      (Theme.of(this).brightness == Brightness.dark ? AppPalette.dark : AppPalette.light);
}

class AppTheme {
  AppTheme._();

  static ThemeData lightTheme() => _buildTheme(Brightness.light, AppPalette.light);

  static ThemeData darkTheme() => _buildTheme(Brightness.dark, AppPalette.dark);

  static ThemeData _buildTheme(Brightness brightness, AppPalette p) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: p.primary,
      onPrimary: Colors.white,
      primaryContainer: p.primaryWash,
      onPrimaryContainer: p.primaryTextOnWash,
      secondary: p.primary,
      onSecondary: Colors.white,
      secondaryContainer: p.surfaceMuted,
      onSecondaryContainer: p.textPrimary,
      tertiary: p.surfaceMuted,
      onTertiary: p.textPrimary,
      tertiaryContainer: p.surfaceMuted,
      onTertiaryContainer: p.textPrimary,
      error: p.primary,
      onError: Colors.white,
      errorContainer: p.primaryWash,
      onErrorContainer: p.primaryTextOnWash,
      surface: p.surface,
      onSurface: p.textPrimary,
      onSurfaceVariant: p.textMuted,
      surfaceContainerLowest: p.surface,
      surfaceContainerLow: p.canvas,
      surfaceContainer: p.surfaceMuted,
      surfaceContainerHigh: p.surfaceMuted,
      surfaceContainerHighest: p.border,
      outline: p.border,
      outlineVariant: p.border,
      surfaceTint: Colors.transparent,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.canvas,
      extensions: [p],
      appBarTheme: AppBarTheme(
        backgroundColor: p.headerBg,
        foregroundColor: p.onHeader,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        shape: Border(bottom: BorderSide(color: p.border)),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.border, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.canvas,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: p.border,
          disabledForegroundColor: p.textMuted,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textPrimary,
          side: BorderSide(color: p.border),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.primaryContrast,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.primary,
        foregroundColor: Colors.white,
        elevation: 3,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return p.primary;
            return p.surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return Colors.white;
            return p.textPrimary;
          }),
          side: WidgetStateProperty.all(BorderSide(color: p.border)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface,
        selectedColor: p.primaryWash,
        checkmarkColor: p.primaryContrast,
        side: BorderSide(color: p.border),
        labelStyle: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: p.primary,
        headerForegroundColor: Colors.white,
        todayBorder: BorderSide(color: p.primaryContrast),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: p.surface,
        dialBackgroundColor: p.surfaceMuted,
        hourMinuteColor: p.surfaceMuted,
        hourMinuteTextColor: p.textPrimary,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.primaryContrast,
        linearTrackColor: p.surfaceMuted,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.primaryContrast, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.primary, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.primaryContrast, width: 1.8),
        ),
        errorStyle: TextStyle(color: p.primaryContrast, fontWeight: FontWeight.w600),
        labelStyle: TextStyle(color: p.textMuted),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return p.textMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return p.primary;
          return p.border;
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        indicatorColor: p.primaryWash,
        surfaceTintColor: Colors.transparent,
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1),
    );
  }
}
