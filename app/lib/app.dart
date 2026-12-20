import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_bank/core/routing/app_router.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/features/auth/auth_controller.dart';

final routerProvider = Provider((ref) => createAppRouter(ref));

class NovaBankApp extends ConsumerWidget {
  const NovaBankApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(authControllerProvider).themeMode;
    return MaterialApp.router(
      title: 'Nova Bank',
      debugShowCheckedModeBanner: false,
      theme: NovaTheme.light(),
      darkTheme: NovaTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
