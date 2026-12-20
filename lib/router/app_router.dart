import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/providers/demo_mode_provider.dart';
import '../core/utils/app_log.dart';
import '../features/alarm/data/wake_alarm_store.dart';
import '../features/alarm/models/wake_alarm.dart';
import '../features/alarm/views/alarm_ring_view.dart';
import '../features/alarm/views/alarms_view.dart';
import '../features/auth/views/login_view.dart';
import '../features/auth/views/register_view.dart';
import '../features/community/views/community_view.dart';
import '../features/home/views/home_view.dart';
import '../features/learn/models/learn_result.dart';
import '../features/learn/views/learn_done_view.dart';
import '../features/learn/views/learn_intro_view.dart';
import '../features/learn/views/learn_view.dart';
import '../features/plan/views/plan_screen.dart';
import '../features/profile/views/biometric_survey_view.dart';
import '../features/profile/views/profile_view.dart';
import '../features/progress/views/progress_view.dart';
import '../features/session/views/session_summary_view.dart';
import '../features/shell/views/app_shell.dart';
import '../features/train/models/exercise.dart';
import '../features/train/views/camera_view.dart';
import '../features/train/views/exercise_detail_view.dart';
import '../features/train/views/train_view.dart';
import '../features/train/views/tutorial_fullscreen_view.dart';

// Wraps a Dart Stream into a ChangeNotifier so GoRouter can re-run redirect
// every time auth state changes (sign in, sign out, token refresh).
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _sub = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/home',
    refreshListenable: GoRouterRefreshStream(
      Supabase.instance.client.auth.onAuthStateChange,
    ),
    redirect: (context, state) {
      // Demo mode bypasses all auth checks — local data only.
      final isDemo = ref.read(demoModeProvider);
      if (isDemo) return null;

      // A ringing alarm must be stoppable even when signed out.
      if (state.matchedLocation.startsWith('/alarm')) return null;

      final isLoggedIn = Supabase.instance.client.auth.currentSession != null;
      final loc = state.matchedLocation;
      final onAuthScreen = loc == '/login' || loc == '/register';

      if (isLoggedIn && onAuthScreen) return '/home';
      if (!isLoggedIn && !onAuthScreen) return '/login';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginView()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterView()),
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(path: '/home', builder: (_, _) => const HomeView()),
          GoRoute(path: '/train', builder: (_, _) => const TrainView()),
          GoRoute(path: '/progress', builder: (_, _) => const ProgressView()),
          GoRoute(path: '/plan', builder: (_, _) => const PlanScreen()),
          GoRoute(path: '/profile', builder: (_, _) => const ProfileView()),
        ],
      ),
      // Full-screen routes — no bottom nav
      GoRoute(path: '/survey', builder: (_, _) => const BiometricSurveyView()),
      GoRoute(path: '/community', builder: (_, _) => const CommunityView()),
      GoRoute(path: '/alarms', builder: (_, _) => const AlarmsView()),
      GoRoute(
        path: '/alarm/ring',
        builder: (context, state) =>
            AlarmRingView(request: state.extra as RingRequest),
      ),
      GoRoute(
        path: '/train/detail',
        builder: (context, state) =>
            ExerciseDetailView(exercise: state.extra as Exercise),
      ),
      GoRoute(
        path: '/train/tutorial',
        builder: (context, state) =>
            TutorialFullscreenView(exercise: state.extra as Exercise),
      ),
      // Optional guided tutorial: hit each target posture to move on.
      GoRoute(
        path: '/train/learn',
        builder: (context, state) =>
            LearnView(exercise: state.extra as Exercise),
      ),
      // Watch the move step by step before the camera lesson.
      GoRoute(
        path: '/train/learn/intro',
        builder: (context, state) =>
            LearnIntroView(exercise: state.extra as Exercise),
      ),
      GoRoute(
        path: '/train/learn/done',
        builder: (context, state) =>
            LearnDoneView(result: state.extra as LearnResult),
      ),
      GoRoute(
        path: '/train/camera',
        // Plan cards pass a CameraLaunch (links the workout to the card);
        // everything else passes the Exercise.
        builder: (context, state) => switch (state.extra) {
          final CameraLaunch l => CameraView(
            exercise: l.exercise,
            planSessionId: l.planSessionId,
          ),
          final extra => CameraView(exercise: extra as Exercise),
        },
      ),
      GoRoute(
        path: '/session/summary',
        builder: (context, state) =>
            SessionSummaryView(data: state.extra as SessionSummaryData),
      ),
    ],
  );

  // One log line per screen change. The delegate also notifies on rebuilds
  // that keep the same location, so only log when the path actually changes.
  String? lastPath;
  void logNav() {
    final path = router.routerDelegate.currentConfiguration.uri.path;
    if (path.isEmpty || path == lastPath) return;
    lastPath = path;
    AppLog.info('Nav', path);
  }

  router.routerDelegate.addListener(logNav);
  ref.onDispose(() => router.routerDelegate.removeListener(logNav));

  // Wake-up alarm: open the jumping-jack screen whenever an alarm starts
  // ringing, including when the alarm itself launched the app. The stream
  // replays the current set, so a cold start still gets it.
  final shownRings = <int>{};
  final ringSub = Alarm.ringing.listen((ringing) {
    shownRings.retainWhere(ringing.containsId); // stopped ones may ring again
    for (final settings in ringing.alarms) {
      if (!shownRings.add(settings.id)) continue;
      final request = WakeAlarmStore.requestFor(settings);
      AppLog.info('Alarm', '#${settings.id} ringing, opening ring screen');
      WidgetsBinding.instance
        ..addPostFrameCallback(
          (_) => router.push('/alarm/ring', extra: request),
        )
        ..scheduleFrame();
    }
  });
  ref.onDispose(ringSub.cancel);
  return router;
});
