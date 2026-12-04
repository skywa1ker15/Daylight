import 'package:daylight/app/routes.dart';
import 'package:daylight/app/theme/theme.dart';
import 'package:daylight/core/utilities/haptics.dart';
import 'package:daylight/core/widgets/glass_nav_bar.dart';
import 'package:daylight/features/dashboard/presentation/today_screen.dart';
import 'package:daylight/features/habits/presentation/habit_detail_screen.dart';
import 'package:daylight/features/habits/presentation/habits_screen.dart';
import 'package:daylight/features/onboarding/presentation/onboarding_screen.dart';
import 'package:daylight/features/routines/presentation/routine_run_screen.dart';
import 'package:daylight/features/settings/presentation/legal_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('onboardingRedirect', () {
    Uri u(String s) => Uri.parse(s);

    test('unknown gate parks on the launch screen and remembers the target', () {
      final to = onboardingRedirect(OnboardingGate.unknown, u('/habits/abc'));
      expect(Uri.parse(to!).path, Routes.launch);
      expect(Uri.parse(to).queryParameters['from'], '/habits/abc');
      expect(onboardingRedirect(OnboardingGate.unknown, u(Routes.launch)), isNull);
    });

    test('required gate sends everything to onboarding except legal/auth', () {
      expect(onboardingRedirect(OnboardingGate.required, u('/today')), Routes.onboarding);
      expect(onboardingRedirect(OnboardingGate.required, u('/launch?from=/today')), Routes.onboarding);
      expect(onboardingRedirect(OnboardingGate.required, u(Routes.onboarding)), isNull);
      expect(onboardingRedirect(OnboardingGate.required, u(Routes.privacy)), isNull);
      expect(onboardingRedirect(OnboardingGate.required, u(Routes.terms)), isNull);
    });

    test('completed gate leaves onboarding/launch and restores safe targets', () {
      expect(onboardingRedirect(OnboardingGate.completed, u(Routes.onboarding)), Routes.today);
      expect(onboardingRedirect(OnboardingGate.completed, u('/launch?from=%2Froutines')), '/routines');
      expect(onboardingRedirect(OnboardingGate.completed, u('/launch?from=%2F%2Fevil.com')), Routes.today);
      expect(onboardingRedirect(OnboardingGate.completed, u('/launch')), Routes.today);
      expect(onboardingRedirect(OnboardingGate.completed, u('/habits')), isNull);
    });

    test('path helpers', () {
      expect(Routes.habitDetail('a b'), '/habits/a%20b');
      expect(Routes.habitEdit('x'), '/habits/x/edit');
      expect(Routes.routineRun('r1'), '/routines/r1/run');
      expect(Routes.reflectionDetail('2026-12-04'), '/daily-reset/2026-12-04');
      expect(Routes.tabs.length, 5);
    });
  });

  group('router', () {
    late ValueNotifier<OnboardingGate> gate;
    late GoRouter router;

    setUp(() {
      Haptics.enabled = false;
      gate = ValueNotifier(OnboardingGate.unknown);
      router = buildRouter(gate: gate);
    });

    tearDown(() {
      router.dispose();
      gate.dispose();
    });

    Future<void> pumpApp(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('redirects to onboarding, then into the app once completed', (tester) async {
      await pumpApp(tester);
      expect(router.state.uri.path, Routes.launch);

      gate.value = OnboardingGate.required;
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingScreen), findsOneWidget);

      gate.value = OnboardingGate.completed;
      await tester.pumpAndSettle();
      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.byType(GlassNavBar), findsOneWidget);
    });

    testWidgets('nav bar switches tabs; back returns to Today', (tester) async {
      gate.value = OnboardingGate.completed;
      await pumpApp(tester);
      expect(find.byType(TodayScreen), findsOneWidget);

      await tester.tap(find.text('Habits'));
      await tester.pumpAndSettle();
      expect(find.byType(HabitsScreen), findsOneWidget);
      expect(router.state.uri.path, Routes.habits);

      final handled = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(handled, isTrue);
      expect(router.state.uri.path, Routes.today);
      expect(find.byType(TodayScreen), findsOneWidget);
    });

    testWidgets('detail routes push above the shell and pop back', (tester) async {
      gate.value = OnboardingGate.completed;
      await pumpApp(tester);
      router.go(Routes.habits);
      await tester.pumpAndSettle();

      router.push(Routes.habitDetail('h1'));
      await tester.pumpAndSettle();
      final detail = tester.widget<HabitDetailScreen>(find.byType(HabitDetailScreen));
      expect(detail.habitId, 'h1');
      // Shell is underneath (offstage) — the nav bar is not visible.
      expect(find.byType(GlassNavBar), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(HabitsScreen), findsOneWidget);
      expect(find.byType(GlassNavBar), findsOneWidget);
    });

    testWidgets('routine run and legal routes resolve with parameters', (tester) async {
      gate.value = OnboardingGate.completed;
      await pumpApp(tester);
      router.push(Routes.routineRun('r9'));
      // The real run screen animates while loading, so pump a fixed duration.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.widget<RoutineRunScreen>(find.byType(RoutineRunScreen)).routineId, 'r9');

      router.go(Routes.terms);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.widget<LegalScreen>(find.byType(LegalScreen)).doc, LegalDoc.terms);
    });

    testWidgets('unknown routes fall back to Today', (tester) async {
      gate.value = OnboardingGate.completed;
      await pumpApp(tester);
      router.go('/definitely/not/a/route');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, Routes.today);
      expect(find.byType(TodayScreen), findsOneWidget);
    });

    testWidgets('reduced motion still navigates correctly', (tester) async {
      gate.value = OnboardingGate.completed;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      router.push(Routes.habitDetail('x'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(HabitDetailScreen), findsOneWidget);
    });
  });
}
