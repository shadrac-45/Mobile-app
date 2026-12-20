import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nova_bank/features/auth/auth_controller.dart';
import 'package:nova_bank/features/auth/auth_models.dart';
import 'package:nova_bank/features/auth/otp_verify_screen.dart';
import 'package:nova_bank/features/auth/pin_reset_screen.dart';
import 'package:nova_bank/features/auth/register_screen.dart';
import 'package:nova_bank/features/auth/sign_in_screen.dart';
import 'package:nova_bank/features/history/receipt_screen.dart';
import 'package:nova_bank/features/home/home_shell.dart';
import 'package:nova_bank/features/payments/airtime_screen.dart';
import 'package:nova_bank/features/payments/bills_screen.dart';
import 'package:nova_bank/features/payments/transfer_screen.dart';

GoRouter createAppRouter(Ref ref) {
  return GoRouter(
    initialLocation: '/sign-in',
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      if (!auth.initialized) return null;
      final path = state.uri.path;
      final isAuthRoute = path == '/sign-in' ||
          path == '/register' ||
          path == '/otp-verify' ||
          path.startsWith('/pin-reset');
      if (!auth.isAuthenticated && !isAuthRoute) return '/sign-in';
      if (auth.isAuthenticated && path == '/sign-in') return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/sign-in',
        builder: (_, _) => const SignInScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (_, _) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/otp-verify',
        builder: (_, state) {
          final args = state.extra as OtpFlowArgs;
          return OtpVerifyScreen(args: args);
        },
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
