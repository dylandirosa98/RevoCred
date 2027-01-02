import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../state/app_controller.dart';

import '../../features/education/presentation/cheat_sheet_screen.dart';
import '../../features/explore/presentation/explore_rewards_screen.dart';
import '../../features/cards/presentation/cards_screen.dart';
import '../../features/auth/presentation/auth_screen.dart';
import '../../features/auth/presentation/account_screen.dart';
import '../../features/profile/presentation/legal_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/onboarding/presentation/questionnaire_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/revo/presentation/revo_screen.dart';
import '../../features/strategy/presentation/strategy_screen.dart';
import '../../features/strategy/presentation/strategy_report_screen.dart';
import '../../shared/widgets/app_shell.dart';

/// Pages that need no account. The cheat sheet and the Points Simulator hold
/// nothing personal for a guest, so they stay open to everyone.
const guestPaths = [
  '/welcome',
  '/questionnaire',
  '/legal',
  '/account-recovery',
  '/cheat-sheet',
  '/explore-rewards',
];

final appRouter = GoRouter(
  initialLocation: '/welcome',
  redirect: (context, route) {
    final container = ProviderScope.containerOf(context, listen: false);
    if (route.uri.path == '/') {
      return container.read(appControllerProvider).isAuthenticated ||
              container.read(appConfigProvider).useMocks
          ? '/home'
          : '/welcome';
    }
    if (container.read(appConfigProvider).useMocks) return null;
    final session = container.read(appControllerProvider);
    final path = route.uri.path;
    if (session.passwordRecovery) {
      return path == '/reset-password' ? null : '/reset-password';
    }
    if (session.isAuthenticated) return null;
    if (guestPaths.contains(path)) return null;
    if (path == '/strategy-report' && session.data?.isPersonalPreview == true) {
      return null;
    }
    return '/welcome';
  },
  errorBuilder: (context, state) {
    final container = ProviderScope.containerOf(context, listen: false);
    final home =
        container.read(appControllerProvider).isAuthenticated ||
        container.read(appConfigProvider).useMocks;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Page not found'),
            FilledButton(
              onPressed: () => context.go(home ? '/home' : '/welcome'),
              child: Text(home ? 'Go to Home' : 'Go to Welcome'),
            ),
          ],
        ),
      ),
    );
  },
  routes: [
    GoRoute(path: '/', redirect: (context, state) => '/welcome'),
    GoRoute(
      path: '/reset-password',
      builder: (context, state) => const AccountScreen(recovery: true),
    ),
    GoRoute(
      path: '/account',
      builder: (context, state) => const AccountScreen(),
    ),
    GoRoute(
      path: '/account-recovery',
      builder: (context, state) => AccountScreen(
        help: true,
        initialEmail: state.extra is String ? state.extra! as String : '',
      ),
    ),
    GoRoute(path: '/legal', builder: (context, state) => const LegalScreen()),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          AppShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/home', pageBuilder: _page(const HomeScreen())),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/cards', pageBuilder: _page(const CardsScreen())),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/strategy',
              pageBuilder: _page(const StrategyScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/revo', pageBuilder: _page(const RevoScreen())),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/profile',
              pageBuilder: _page(const ProfileScreen()),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/questionnaire',
      pageBuilder: _detailPage(const QuestionnaireScreen()),
    ),
    GoRoute(
      path: '/explore-rewards',
      pageBuilder: _detailPage(
        const _DataReady(guests: true, child: ExploreRewardsScreen()),
      ),
    ),
    GoRoute(
      path: '/cheat-sheet',
      pageBuilder: _detailPage(const CheatSheetScreen()),
    ),
    GoRoute(
      path: '/strategy-report',
      pageBuilder: _detailPage(const _DataReady(child: StrategyReportScreen())),
    ),
    GoRoute(
      path: '/welcome',
      builder: (context, state) => AuthScreen(
        savePlan: state.uri.queryParameters['save'] == 'true',
        returnToReport: state.uri.queryParameters['from'] == 'report',
        signIn: state.uri.queryParameters['signin'] == 'true',
      ),
    ),
  ],
);

Page<void> Function(BuildContext, GoRouterState) _page(Widget child) =>
    (context, state) => NoTransitionPage<void>(
      key: state.pageKey,
      child: _DataReady(child: child),
    );

/// Restored sessions may reach a deep link before the API bootstrap completes.
/// Never build account content with missing data or a signed-out demo profile.
class _DataReady extends ConsumerWidget {
  const _DataReady({required this.child, this.guests = false});
  final Widget child;

  /// Show [child] to people who are not signed in.
  final bool guests;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appControllerProvider);
    final mocks = ref.watch(appConfigProvider).useMocks;
    if (!mocks &&
        !state.isAuthenticated &&
        state.data?.isPersonalPreview != true) {
      return guests ? child : const SizedBox.shrink();
    }
    if (state.data == null) {
      return BrandedLoadingScreen(
        error: state.error,
        onRetry: () => ref.read(appControllerProvider.notifier).refresh(),
      );
    }
    return child;
  }
}

/// On iPhone these are ordinary pages, so swiping from the left edge goes
/// back. A custom transition would switch that gesture off.
Page<void> Function(BuildContext, GoRouterState) _detailPage(Widget child) =>
    (context, state) =>
        !kIsWeb && Theme.of(context).platform == TargetPlatform.iOS
        ? MaterialPage<void>(key: state.pageKey, child: child)
        : CustomTransitionPage<void>(
            key: state.pageKey,
            child: child,
            transitionDuration: const Duration(milliseconds: 190),
            reverseTransitionDuration: const Duration(milliseconds: 150),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
                  final curve = CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                    reverseCurve: Curves.easeInCubic,
                  );
                  return FadeTransition(
                    opacity: curve,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, .025),
                        end: Offset.zero,
                      ).animate(curve),
                      child: child,
                    ),
                  );
                },
          );
