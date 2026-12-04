import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'accent_palette.dart';
import 'app_text.dart';
import 'daylight_theme.dart';
import 'page_transitions.dart';
import 'tokens.dart';

/// Builds the complete light and dark [ThemeData] for Daylight.
///
/// Material 3 is the component foundation but every visible default is
/// restyled toward the calm glass look: transparent scaffolds (the
/// `AmbientBackground` paints behind), no ink splashes, hairline borders and
/// soft rounded surfaces.
abstract final class AppTheme {
  static ThemeData light([String? accentKey]) =>
      _build(DaylightTheme.light(AccentPalette.of(accentKey)));

  static ThemeData dark([String? accentKey]) =>
      _build(DaylightTheme.dark(AccentPalette.of(accentKey)));

  /// Status / navigation bar styling for a brightness: transparent bars with
  /// icons contrasting the background (edge-to-edge).
  static SystemUiOverlayStyle overlayStyleFor(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: const Color(0x00000000),
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: brightness,
      systemNavigationBarColor: const Color(0x00000000),
      systemNavigationBarDividerColor: const Color(0x00000000),
      systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
      systemStatusBarContrastEnforced: false,
    );
  }

  static ThemeData _build(DaylightTheme dl) {
    final dark = dl.isDark;
    final scheme = ColorScheme(
      brightness: dl.brightness,
      primary: dl.accent,
      onPrimary: dl.onAccent,
      primaryContainer: dl.accentSoft,
      onPrimaryContainer: dl.textPrimary,
      secondary: dl.accentSecondary,
      onSecondary: dl.onAccent,
      secondaryContainer: dl.accentSoft,
      onSecondaryContainer: dl.textPrimary,
      tertiary: dl.success,
      onTertiary: const Color(0xFFFFFFFF),
      error: dl.danger,
      onError: const Color(0xFFFFFFFF),
      errorContainer: dl.danger.withValues(alpha: 0.14),
      onErrorContainer: dl.danger,
      surface: dark ? const Color(0xFF141417) : const Color(0xFFFBFAF8),
      onSurface: dl.textPrimary,
      onSurfaceVariant: dl.textSecondary,
      surfaceContainerLowest: dark ? const Color(0xFF0E0E10) : const Color(0xFFFFFFFF),
      surfaceContainerLow: dark ? const Color(0xFF161619) : const Color(0xFFFAF9F6),
      surfaceContainer: dark ? const Color(0xFF1B1B1F) : const Color(0xFFF3F1EC),
      surfaceContainerHigh: dark ? const Color(0xFF212126) : const Color(0xFFEEEBE5),
      surfaceContainerHighest: dark ? const Color(0xFF28282E) : const Color(0xFFE8E5DE),
      outline: dark ? const Color(0x33FFFFFF) : const Color(0x261C1C1E),
      outlineVariant: dl.divider,
      shadow: dl.shadow,
      scrim: dl.scrim,
      inverseSurface: dark ? const Color(0xFFF5F5F7) : const Color(0xFF1C1C1E),
      onInverseSurface: dark ? const Color(0xFF1C1C1E) : const Color(0xFFF5F5F7),
      inversePrimary: dl.accentSecondary,
      surfaceTint: const Color(0x00000000),
    );

    final textTheme = _textTheme(dl);
    final roundedMd = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md));
    final transitions = const DaylightPageTransitionsBuilder();

    OutlineInputBorder inputBorder(Color color, [double width = Strokes.fine]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: dl.brightness,
      colorScheme: scheme,
      fontFamily: 'Inter',
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      extensions: [dl],
      scaffoldBackgroundColor: const Color(0x00000000),
      canvasColor: dl.background,
      cardColor: dl.glassFill,
      dividerColor: dl.divider,
      disabledColor: dl.textTertiary,
      hintColor: dl.textTertiary,
      splashFactory: NoSplash.splashFactory,
      splashColor: const Color(0x00000000),
      highlightColor: dl.textPrimary.withValues(alpha: 0.04),
      hoverColor: dl.textPrimary.withValues(alpha: 0.03),
      focusColor: dl.accent.withValues(alpha: 0.12),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      iconTheme: IconThemeData(color: dl.textPrimary, size: 22),
      primaryIconTheme: IconThemeData(color: dl.accent, size: 22),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values) platform: transitions,
        },
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: const Color(0x00000000),
        surfaceTintColor: const Color(0x00000000),
        foregroundColor: dl.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppText.headline.copyWith(color: dl.textPrimary),
        systemOverlayStyle: overlayStyleFor(dl.brightness),
        iconTheme: IconThemeData(color: dl.textPrimary),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: dark ? const Color(0x14FFFFFF) : const Color(0x99FFFFFF),
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: 14),
        hintStyle: AppText.body.copyWith(color: dl.textTertiary),
        labelStyle: AppText.body.copyWith(color: dl.textSecondary),
        floatingLabelStyle: AppText.caption.copyWith(color: dl.accent),
        helperStyle: AppText.caption.copyWith(color: dl.textSecondary),
        errorStyle: AppText.caption.copyWith(color: dl.danger),
        prefixIconColor: dl.textSecondary,
        suffixIconColor: dl.textSecondary,
        border: inputBorder(dl.glassBorder),
        enabledBorder: inputBorder(dl.glassBorder),
        disabledBorder: inputBorder(dl.glassBorder.withValues(alpha: 0.04)),
        focusedBorder: inputBorder(dl.accent, 1.2),
        errorBorder: inputBorder(dl.danger.withValues(alpha: 0.7)),
        focusedErrorBorder: inputBorder(dl.danger, 1.2),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: dl.accent,
        selectionColor: dl.accent.withValues(alpha: 0.28),
        selectionHandleColor: dl.accent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: dark ? const Color(0xF21C1C21) : const Color(0xF7FFFFFF),
        surfaceTintColor: const Color(0x00000000),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.xl),
          side: BorderSide(color: dl.glassBorder, width: Strokes.fine),
        ),
        titleTextStyle: AppText.title.copyWith(color: dl.textPrimary),
        contentTextStyle: AppText.body.copyWith(color: dl.textSecondary),
        barrierColor: dl.scrim,
        insetPadding: const EdgeInsets.symmetric(horizontal: Space.xxl, vertical: Space.xxl),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: const Color(0x00000000),
        modalBackgroundColor: const Color(0x00000000),
        surfaceTintColor: const Color(0x00000000),
        elevation: 0,
        modalElevation: 0,
        modalBarrierColor: dl.scrim,
        showDragHandle: false,
        clipBehavior: Clip.none,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xF22A2A30) : const Color(0xF21C1C1E),
        contentTextStyle: AppText.bodyStrong.copyWith(color: const Color(0xFFF5F5F7)),
        actionTextColor: dl.accentSecondary,
        elevation: 0,
        insetPadding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return dark ? const Color(0xFF5A5A60) : const Color(0xFFF2F2F2);
          }
          return const Color(0xFFFFFFFF);
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return states.contains(WidgetState.disabled)
                ? dl.accent.withValues(alpha: 0.35)
                : dl.accent;
          }
          return dark ? const Color(0x29FFFFFF) : const Color(0x1F1C1C1E);
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Color(0x00000000)),
        trackOutlineWidth: const WidgetStatePropertyAll(0),
        thumbIcon: const WidgetStatePropertyAll(null),
        overlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: dl.accent,
        inactiveTrackColor: dark ? const Color(0x24FFFFFF) : const Color(0x1A1C1C1E),
        thumbColor: const Color(0xFFFFFFFF),
        overlayColor: dl.accent.withValues(alpha: 0.12),
        trackHeight: 4,
        valueIndicatorColor: dark ? const Color(0xFF2A2A30) : const Color(0xFF1C1C1E),
        valueIndicatorTextStyle: AppText.label.copyWith(color: const Color(0xFFF5F5F7)),
        showValueIndicator: ShowValueIndicator.onDrag,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: dl.glassFill,
        selectedColor: dl.accentSoft,
        disabledColor: dl.glassFill.withValues(alpha: 0.4),
        side: BorderSide(color: dl.glassBorder, width: Strokes.fine),
        shape: const StadiumBorder(),
        labelStyle: AppText.caption.copyWith(color: dl.textPrimary, fontWeight: FontWeight.w500),
        secondaryLabelStyle: AppText.caption.copyWith(color: dl.accent),
        padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs),
        checkmarkColor: dl.accent,
        showCheckmark: false,
        elevation: 0,
        pressElevation: 0,
        surfaceTintColor: const Color(0x00000000),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(dl.textTertiary.withValues(alpha: 0.5)),
        radius: const Radius.circular(Radii.pill),
        thickness: const WidgetStatePropertyAll(3),
        crossAxisMargin: 2,
        mainAxisMargin: 4,
      ),
      dividerTheme: DividerThemeData(color: dl.divider, thickness: Strokes.hairline, space: 1),
      listTileTheme: ListTileThemeData(
        iconColor: dl.textSecondary,
        textColor: dl.textPrimary,
        titleTextStyle: AppText.bodyStrong.copyWith(color: dl.textPrimary),
        subtitleTextStyle: AppText.caption.copyWith(color: dl.textSecondary),
        shape: roundedMd,
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg),
      ),
      cardTheme: CardThemeData(
        color: dl.glassFill,
        surfaceTintColor: const Color(0x00000000),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(color: dl.glassBorder, width: Strokes.fine),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: dl.accent,
          foregroundColor: dl.onAccent,
          textStyle: AppText.label,
          minimumSize: const Size(64, 52),
          shape: roundedMd,
          elevation: 0,
          splashFactory: NoSplash.splashFactory,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: dl.accent,
          foregroundColor: dl.onAccent,
          textStyle: AppText.label,
          minimumSize: const Size(64, 52),
          shape: roundedMd,
          elevation: 0,
          shadowColor: const Color(0x00000000),
          splashFactory: NoSplash.splashFactory,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: dl.textPrimary,
          textStyle: AppText.label,
          minimumSize: const Size(64, 52),
          shape: roundedMd,
          side: BorderSide(color: dl.glassBorder, width: Strokes.regular),
          splashFactory: NoSplash.splashFactory,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: dl.accent,
          textStyle: AppText.label,
          shape: roundedMd,
          splashFactory: NoSplash.splashFactory,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: dl.textPrimary,
          splashFactory: NoSplash.splashFactory,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: dl.accent,
        linearTrackColor: dl.accentSoft,
        circularTrackColor: dl.accentSoft,
        linearMinHeight: 4,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? dl.accent : const Color(0x00000000),
        ),
        checkColor: WidgetStatePropertyAll(dl.onAccent),
        side: BorderSide(color: dl.textTertiary, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? dl.accent : dl.textTertiary,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: dark ? const Color(0xF22A2A30) : const Color(0xF21C1C1E),
          borderRadius: BorderRadius.circular(Radii.xs),
        ),
        textStyle: AppText.caption.copyWith(color: const Color(0xFFF5F5F7)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: dark ? const Color(0xF21C1C21) : const Color(0xF7FFFFFF),
        surfaceTintColor: const Color(0x00000000),
        elevation: 8,
        shadowColor: dl.shadow,
        textStyle: AppText.body.copyWith(color: dl.textPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          side: BorderSide(color: dl.glassBorder, width: Strokes.fine),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: dark ? const Color(0xFF1C1C21) : const Color(0xFFFFFFFF),
        surfaceTintColor: const Color(0x00000000),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl)),
        headerForegroundColor: dl.textPrimary,
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: dark ? const Color(0xFF1C1C21) : const Color(0xFFFFFFFF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl)),
        dialBackgroundColor: dl.accentSoft,
        hourMinuteShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
        dayPeriodShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.sm)),
      ),
    );
  }

  static TextTheme _textTheme(DaylightTheme dl) {
    final primary = dl.textPrimary;
    final secondary = dl.textSecondary;
    return TextTheme(
      displayLarge: AppText.hero.copyWith(color: primary),
      displayMedium: AppText.display.copyWith(color: primary, fontSize: 40),
      displaySmall: AppText.display.copyWith(color: primary),
      headlineLarge: AppText.display.copyWith(color: primary, fontSize: 30),
      headlineMedium: AppText.title.copyWith(color: primary, fontSize: 26),
      headlineSmall: AppText.title.copyWith(color: primary),
      titleLarge: AppText.title.copyWith(color: primary, fontSize: 20),
      titleMedium: AppText.headline.copyWith(color: primary),
      titleSmall: AppText.bodyStrong.copyWith(color: primary, fontSize: 14),
      bodyLarge: AppText.body.copyWith(color: primary, fontSize: 16),
      bodyMedium: AppText.body.copyWith(color: primary),
      bodySmall: AppText.caption.copyWith(color: secondary),
      labelLarge: AppText.label.copyWith(color: primary),
      labelMedium: AppText.overline.copyWith(color: secondary, letterSpacing: 0.2),
      labelSmall: AppText.overline.copyWith(color: secondary, fontSize: 11),
    );
  }
}
