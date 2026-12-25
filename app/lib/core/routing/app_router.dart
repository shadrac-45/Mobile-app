import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ember_bank/features/alerts/alerts_screen.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';
import 'package:ember_bank/features/auth/auth_models.dart';
import 'package:ember_bank/features/auth/otp_verify_screen.dart';
import 'package:ember_bank/features/auth/pin_reset_screen.dart';
import 'package:ember_bank/features/auth/sign_in_screen.dart';
import 'package:ember_bank/features/auth/splash_screen.dart';
import 'package:ember_bank/features/auth/welcome_screen.dart';
import 'package:ember_bank/features/history/receipt_screen.dart';
import 'package:ember_bank/features/home/home_shell.dart';
import 'package:ember_bank/features/home/receive_money_screen.dart';
import 'package:ember_bank/features/onboarding/onboarding_flow_screen.dart';
import 'package:ember_bank/features/payments/airtime_screen.dart';
import 'package:ember_bank/features/payments/bills_screen.dart';
import 'package:ember_bank/features/payments/transfer_screen.dart';

GoRouter createAppRouter(Ref ref) {
  return GoRouter(
    initialLocation: '/splash',
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final path = state.uri.path;
      // Never interrupt the opening splash animation while it plays.
      if (path == '/splash') return null;
      if (!auth.initialized) return null;
      final isAuthRoute = path == '/welcome' ||
          path == '/sign-in' ||
          path == '/register' ||
          path == '/otp-verify' ||
          path.startsWith('/pin-reset');
      if (!auth.isAuthenticated && !isAuthRoute) return '/sign-in';
      if (auth.isAuthenticated && (path == '/welcome' || path == '/sign-in')) {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const SplashScreen(),
      ),
      GoRoute(
        path: '/welcome',
        builder: (_, _) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/sign-in',
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 420),
          child: const SignInScreen(),
          transitionsBuilder: (context, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      ),
      GoRoute(
        path: '/register',
        builder: (_, _) => const OnboardingFlowScreen(),
      ),
      GoRoute(
        path: '/otp-verify',
        builder: (_, state) =>
            OtpVerifyScreen(args: state.extra as OtpFlowArgs),
      ),
      GoRoute(
        path: '/pin-reset',
        builder: (_, _) => const PinResetRequestScreen(),
      ),
      GoRoute(
        path: '/pin-reset/confirm',
        builder: (_, state) =>
            PinResetConfirmScreen(resetToken: state.extra.toString()),
      ),
      GoRoute(
        path: '/home',
        builder: (_, _) => const HomeShell(),
      ),
      GoRoute(
        path: '/alerts',
        builder: (_, _) => const AlertsScreen(),
      ),
      GoRoute(
        path: '/receive',
        builder: (_, state) =>
            ReceiveMoneyScreen(accountId: state.extra as String?),
      ),
      GoRoute(
        path: '/transfer',
        builder: (_, state) =>
            TransferScreen(accountId: state.extra as String?),
      ),
      GoRoute(
        path: '/bills',
        builder: (_, state) => BillsScreen(accountId: state.extra as String?),
      ),
      GoRoute(
        path: '/airtime',
        builder: (_, state) => AirtimeScreen(accountId: state.extra as String?),
      ),
      GoRoute(
        path: '/receipt/:id',
        builder: (_, state) =>
            ReceiptScreen(transactionId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      ),
    ],
  );
}
