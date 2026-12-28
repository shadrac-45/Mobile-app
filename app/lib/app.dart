import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/routing/app_router.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/connectivity_banner.dart';
import 'package:ember_bank/core/widgets/ember_backdrop.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';

final routerProvider = Provider((ref) => createAppRouter(ref));

double _resolveTextScaleFactor(String scale) {
  return switch (scale) {
    '1.1' => 1.15,
    '1.2' => 1.22,
    '1.3' => 1.3,
    '0.9' => 0.92,
    _ => 1.0,
  };
}

class EmberBankApp extends ConsumerWidget {
  const EmberBankApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final auth = ref.watch(authControllerProvider);
    final scaleFactor = _resolveTextScaleFactor(auth.textScale);
    return MaterialApp.router(
      title: 'Ember Bank',
      debugShowCheckedModeBanner: false,
      theme: EmberTheme.light(),
      darkTheme: EmberTheme.dark(),
      themeMode: auth.themeMode,
      routerConfig: router,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(scaleFactor),
            disableAnimations: auth.reduceMotion || mq.disableAnimations,
          ),
          child: EmberBackdrop(
            reduceTransparency: auth.reduceTransparency,
            reduceMotion: auth.reduceMotion,
            child: ConnectivityBannerHost(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}
