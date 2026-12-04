import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/utilities/motion.dart';
import '../features/authentication/presentation/auth_screen.dart';
import '../features/daily_reset/presentation/daily_reset_screen.dart';
import '../features/daily_reset/presentation/reflection_detail_screen.dart';
import '../features/daily_reset/presentation/reflection_history_screen.dart';
import '../features/dashboard/presentation/today_screen.dart';
import '../features/habits/presentation/habit_detail_screen.dart';
import '../features/habits/presentation/habit_editor_screen.dart';
import '../features/habits/presentation/habits_screen.dart';
import '../features/insights/presentation/insights_screen.dart';
import '../features/notifications/presentation/notification_settings_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/routines/presentation/routine_detail_screen.dart';
import '../features/routines/presentation/routine_editor_screen.dart';
import '../features/routines/presentation/routine_run_screen.dart';
import '../features/routines/presentation/routines_screen.dart';
import '../features/settings/presentation/about_screen.dart';
import '../features/settings/presentation/account_screen.dart';
import '../features/settings/presentation/appearance_settings_screen.dart';
import '../features/settings/presentation/data_privacy_screen.dart';
import '../features/settings/presentation/legal_screen.dart';
import '../features/subscriptions/presentation/premium_screen.dart';
import 'app_shell.dart';
import 'launch_screen.dart';
import 'theme/page_transitions.dart';

/// Route paths (ARCHITECTURE §8). Use the helpers for parameterised paths:
/// `context.push(Routes.habitDetail(id))`.
abstract final class Routes {
  static const String launch = '/launch';
  static const String onboarding = '/onboarding';

  static const String today = '/today';
  static const String habits = '/habits';
  static const String routines = '/routines';
  static const String insights = '/insights';
  static const String profile = '/profile';

  static const String habitNew = '/habits/new';
  static String habitDetail(String id) => '/habits/${Uri.encodeComponent(id)}';
  static String habitEdit(String id) => '/habits/${Uri.encodeComponent(id)}/edit';

  static const String routineNew = '/routines/new';
  static String routineDetail(String id) => '/routines/${Uri.encodeComponent(id)}';
  static String routineEdit(String id) => '/routines/${Uri.encodeComponent(id)}/edit';
  static String routineRun(String id) => '/routines/${Uri.encodeComponent(id)}/run';

  static const String dailyReset = '/daily-reset';
  static const String reflectionHistory = '/daily-reset/history';

  /// [isoDate] is a local date `yyyy-MM-dd`.
  static String reflectionDetail(String isoDate) => '/daily-reset/$isoDate';

  static const String premium = '/premium';
  static const String auth = '/auth';

  static const String appearanceSettings = '/settings/appearance';
  static const String notificationSettings = '/settings/notifications';
  static const String account = '/settings/account';
  static const String dataPrivacy = '/settings/data';

  static const String privacy = '/legal/privacy';
  static const String terms = '/legal/terms';
  static const String about = '/about';

  /// Tab roots in shell branch order (matches the nav bar).
  static const List<String> tabs = [today, habits, routines, insights, profile];

  /// Routes reachable while onboarding is not completed.
  static const Set<String> allowedBeforeOnboarding = {onboarding, privacy, terms, auth};
}

/// Whether the router should hold the user in onboarding.
enum OnboardingGate {
  /// Profile not loaded yet: show the launch screen.
  unknown,

  /// Onboarding not completed: everything goes to `/onboarding`.
  required,

  /// Normal navigation.
  completed,
}

/// Pure redirect rule (unit-testable). Returns the location to redirect to,
/// or null to stay.
String? onboardingRedirect(OnboardingGate gate, Uri uri) {
  final path = uri.path;
  switch (gate) {
    case OnboardingGate.unknown:
      if (path == Routes.launch) return null;
      return Uri(path: Routes.launch, queryParameters: {'from': uri.toString()}).toString();
    case OnboardingGate.required:
      if (Routes.allowedBeforeOnboarding.contains(path)) return null;
      return Routes.onboarding;
    case OnboardingGate.completed:
      if (path == Routes.launch) {
        return _safeReturnLocation(uri.queryParameters['from']) ?? Routes.today;
      }
      if (path == Routes.onboarding) return Routes.today;
      return null;
  }
}

String? _safeReturnLocation(String? from) {
  if (from == null || !from.startsWith('/') || from.startsWith('//')) return null;
  final path = Uri.tryParse(from)?.path;
  if (path == null || path == Routes.launch || path == Routes.onboarding || path == '/') {
    return null;
  }
  return from;
}

/// Builds the app's [GoRouter]. [gate] drives the onboarding redirect and is
/// also the router's refresh listenable, so the redirect re-evaluates as
/// soon as onboarding completes.
GoRouter buildRouter({
  required ValueListenable<OnboardingGate> gate,
  String initialLocation = Routes.today,
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  final rootKey = navigatorKey ?? GlobalKey<NavigatorState>(debugLabel: 'root');

  return GoRouter(
    navigatorKey: rootKey,
    initialLocation: initialLocation,
    refreshListenable: gate,
    redirect: (context, state) {
      if (state.uri.path == '/') return Routes.today;
      return onboardingRedirect(gate.value, state.uri);
    },
    // Unknown locations fall back to Today instead of an error page.
    onException: (context, state, router) => router.go(Routes.today),
    routes: [
      GoRoute(
        path: Routes.launch,
        pageBuilder: (context, state) =>
            NoTransitionPage<void>(key: state.pageKey, child: const LaunchScreen()),
      ),
      GoRoute(
        path: Routes.onboarding,
        pageBuilder: (context, state) => _fadePage(context, state, const OnboardingScreen()),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.today,
                pageBuilder: (context, state) => _tabPage(state, const TodayScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.habits,
                pageBuilder: (context, state) => _tabPage(state, const HabitsScreen()),
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: rootKey,
                    pageBuilder: (context, state) =>
                        _fadePage(context, state, const HabitEditorScreen()),
                  ),
                  GoRoute(
                    path: ':id',
                    parentNavigatorKey: rootKey,
                    pageBuilder: (context, state) => _fadePage(
                      context,
                      state,
                      HabitDetailScreen(habitId: state.pathParameters['id']!),
                    ),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: rootKey,
                        pageBuilder: (context, state) => _fadePage(
                          context,
                          state,
                          HabitEditorScreen(habitId: state.pathParameters['id']),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.routines,
                pageBuilder: (context, state) => _tabPage(state, const RoutinesScreen()),
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: rootKey,
                    pageBuilder: (context, state) =>
                        _fadePage(context, state, const RoutineEditorScreen()),
                  ),
                  GoRoute(
                    path: ':id',
                    parentNavigatorKey: rootKey,
                    pageBuilder: (context, state) => _fadePage(
                      context,
                      state,
                      RoutineDetailScreen(routineId: state.pathParameters['id']!),
                    ),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: rootKey,
                        pageBuilder: (context, state) => _fadePage(
                          context,
                          state,
                          RoutineEditorScreen(routineId: state.pathParameters['id']),
                        ),
                      ),
                      GoRoute(
                        path: 'run',
                        parentNavigatorKey: rootKey,
                        pageBuilder: (context, state) => _fadePage(
                          context,
                          state,
                          RoutineRunScreen(routineId: state.pathParameters['id']!),
                          fullscreen: true,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.insights,
                pageBuilder: (context, state) => _tabPage(state, const InsightsScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.profile,
                pageBuilder: (context, state) => _tabPage(state, const ProfileScreen()),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.dailyReset,
        pageBuilder: (context, state) => _fadePage(context, state, const DailyResetScreen()),
        routes: [
          GoRoute(
            path: 'history',
            pageBuilder: (context, state) =>
                _fadePage(context, state, const ReflectionHistoryScreen()),
          ),
          GoRoute(
            path: ':date',
            pageBuilder: (context, state) => _fadePage(
              context,
              state,
              ReflectionDetailScreen(date: state.pathParameters['date']!),
            ),
          ),
        ],
      ),
      GoRoute(
        path: Routes.premium,
        pageBuilder: (context, state) =>
            _fadePage(context, state, const PremiumScreen(), fullscreen: true),
      ),
      GoRoute(
        path: Routes.auth,
        pageBuilder: (context, state) => _fadePage(context, state, const AuthScreen()),
      ),
      GoRoute(
        path: Routes.appearanceSettings,
        pageBuilder: (context, state) =>
            _fadePage(context, state, const AppearanceSettingsScreen()),
      ),
      GoRoute(
        path: Routes.notificationSettings,
        pageBuilder: (context, state) =>
            _fadePage(context, state, const NotificationSettingsScreen()),
      ),
      GoRoute(
        path: Routes.account,
        pageBuilder: (context, state) => _fadePage(context, state, const AccountScreen()),
      ),
      GoRoute(
        path: Routes.dataPrivacy,
        pageBuilder: (context, state) => _fadePage(context, state, const DataPrivacyScreen()),
      ),
      GoRoute(
        path: Routes.privacy,
        pageBuilder: (context, state) =>
            _fadePage(context, state, const LegalScreen(doc: LegalDoc.privacy)),
      ),
      GoRoute(
        path: Routes.terms,
        pageBuilder: (context, state) =>
            _fadePage(context, state, const LegalScreen(doc: LegalDoc.terms)),
      ),
      GoRoute(
        path: Routes.about,
        pageBuilder: (context, state) => _fadePage(context, state, const AboutScreen()),
      ),
    ],
  );
}

Page<void> _tabPage(GoRouterState state, Widget child) =>
    NoTransitionPage<void>(key: state.pageKey, name: state.name, child: child);

/// Fade + slight rise for pushed screens; [fullscreen] uses the stronger
/// fade-up (routine run, paywall). Zero-length under reduced motion.
Page<void> _fadePage(
  BuildContext context,
  GoRouterState state,
  Widget child, {
  bool fullscreen = false,
}) {
  final reduced = Motion.isReduced(context);
  return CustomTransitionPage<void>(
    key: state.pageKey,
    name: state.name,
    child: child,
    transitionDuration: reduced ? Duration.zero : DaylightTransitions.duration,
    reverseTransitionDuration: reduced ? Duration.zero : DaylightTransitions.reverseDuration,
    transitionsBuilder: fullscreen ? DaylightTransitions.fadeUp : DaylightTransitions.fadeThrough,
  );
}
