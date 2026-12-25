import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ember_bank/core/theme/glass_tokens.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';

/// Transfers tab hub shown inside [HomeShell] (keeps dock visible on tab,
/// hidden during actual payment flows pushed on top).
class TransfersTabScreen extends ConsumerWidget {
  const TransfersTabScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reduceT = ref.watch(authControllerProvider).reduceTransparency;
    final bottomPad =
        EmberGlassTokens.dockBottomClearance + MediaQuery.paddingOf(context).bottom;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Transfers')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
        children: [
          EmberGlassSurface(
            level: GlassLevel.level1,
            borderRadius: 16,
            padding: const EdgeInsets.all(14),
            reduceTransparency: reduceT,
            child: Text(
              'Bank names are real. Every account and transfer in this demo is simulated.',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? EmberColors.darkInk : EmberColors.lightInk,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListTile(
                  minTileHeight: 60,
                  leading: const Icon(Icons.north_east_rounded),
                  title: const Text(
                    'Send Money',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('Transfer to a person at any Ghanaian bank'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/transfer'),
                ),
                const Divider(height: 1),
                ListTile(
                  minTileHeight: 60,
                  leading: const Icon(Icons.south_west_rounded),
                  title: const Text(
                    'Receive Money',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('View masked number, reveal, copy or share'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/receive'),
                ),
                const Divider(height: 1),
                ListTile(
                  minTileHeight: 60,
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: const Text(
                    'Pay Bills',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('Electricity, water, internet, and services'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/bills'),
                ),
                const Divider(height: 1),
                ListTile(
                  minTileHeight: 60,
                  leading: const Icon(Icons.phone_android_rounded),
                  title: const Text(
                    'Airtime',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('MTN, Telecel, and AT (fee-free)'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/airtime'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
