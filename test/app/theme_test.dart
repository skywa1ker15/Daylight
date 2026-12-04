import 'package:daylight/app/app_frame.dart';
import 'package:daylight/app/theme/theme.dart';
import 'package:daylight/core/widgets/ambient_background.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('AppTheme', () {
    test('light theme uses the off-white / charcoal palette', () {
      final theme = AppTheme.light();
      final dl = theme.extension<DaylightTheme>()!;
      expect(theme.brightness, Brightness.light);
      expect(theme.useMaterial3, isTrue);
      expect(dl.background, const Color(0xFFF6F4F0));
      expect(dl.textPrimary, const Color(0xFF1C1C1E));
      expect(dl.accent, AccentPalette.amber.primary);
      expect(theme.colorScheme.primary, dl.accent);
      // Scaffolds are transparent so the ambient background shows through.
      expect(theme.scaffoldBackgroundColor.a, 0);
      expect(theme.splashFactory, NoSplash.splashFactory);
    });

    test('dark theme uses midnight black with white type', () {
      final theme = AppTheme.dark();
      final dl = theme.extension<DaylightTheme>()!;
      expect(theme.brightness, Brightness.dark);
      expect(dl.background, const Color(0xFF0A0A0C));
      expect(dl.textPrimary, const Color(0xFFF5F5F7));
      expect(dl.glassBorder.a, lessThan(0.15));
      expect(dl.isDark, isTrue);
    });

    test('accent keys resolve; unknown keys fall back to amber', () {
      expect(AppTheme.light('ocean').extension<DaylightTheme>()!.accent, AccentPalette.ocean.primary);
      expect(AppTheme.light('bogus').extension<DaylightTheme>()!.accent, AccentPalette.amber.primary);
      expect(AccentPalette.of(null), AccentPalette.amber);
      expect(AccentPalette.all.map((p) => p.key),
          ['amber', 'sunset', 'rose', 'ocean', 'sage', 'violet']);
      expect(AccentPalette.all.where((p) => !p.isPremium).map((p) => p.key), ['amber']);
    });

    test('DaylightTheme.lerp interpolates every token', () {
      final light = DaylightTheme.light(AccentPalette.amber);
      final dark = DaylightTheme.dark(AccentPalette.amber);
      expect(light.lerp(dark, 0).background, light.background);
      expect(light.lerp(dark, 1).background, dark.background);
      final mid = light.lerp(dark, 0.5);
      expect(mid.background, Color.lerp(light.background, dark.background, 0.5));
      expect(mid.blurSigma, (light.blurSigma + dark.blurSigma) / 2);
      expect(mid.ambient.length, 3);
      expect(light.lerp(null, 0.5), same(light));
    });
  });

  group('theme switching', () {
    Widget app(ThemeMode mode) => MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          builder: (context, child) => DaylightAppFrame(child: child!),
          home: Builder(
            builder: (context) => Text(
              'probe',
              style: TextStyle(color: context.dl.textPrimary),
            ),
          ),
        );

    Color probeColor(WidgetTester tester) => tester.widget<Text>(find.text('probe')).style!.color!;

    AmbientPainter ambientPainter(WidgetTester tester) => tester
        .widget<CustomPaint>(find.byKey(const ValueKey('ambient-background')))
        .painter! as AmbientPainter;

    testWidgets('light → dark swaps colours and the ambient background', (tester) async {
      await tester.pumpWidget(app(ThemeMode.light));
      expect(probeColor(tester), const Color(0xFF1C1C1E));
      expect(ambientPainter(tester).background, const Color(0xFFF6F4F0));

      await tester.pumpWidget(app(ThemeMode.dark));
      await tester.pumpAndSettle();
      expect(probeColor(tester), const Color(0xFFF5F5F7));
      expect(ambientPainter(tester).background, const Color(0xFF0A0A0C));
    });

    testWidgets('app frame clamps extreme text scaling', (tester) async {
      late double scale;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(3)),
          child: MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => DaylightAppFrame(child: child!),
            home: Builder(builder: (context) {
              scale = MediaQuery.textScalerOf(context).scale(10) / 10;
              return const SizedBox();
            }),
          ),
        ),
      );
      expect(scale, DaylightAppFrame.maxTextScale);
    });
  });
}
