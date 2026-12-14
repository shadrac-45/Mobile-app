import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_bank/core/routing/app_router.dart';

final routerProvider = Provider((ref) => createAppRouter());

class NovaBankApp extends ConsumerWidget {
  const NovaBankApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'Nova Bank',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
    );
  }
}
