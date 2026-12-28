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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            reduceTransparency: reduceT,
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 19,
                  color: isDark ? EmberColors.brandInkDark : EmberColors.brand,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Bank names are real. Every account and transfer in this demo is simulated.',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? EmberColors.darkInk : EmberColors.lightInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                _TransferHubRow(
                  icon: Icons.north_east_rounded,
                  title: 'Send Money',
                  subtitle: 'Transfer to a person at any Ghanaian bank',
                  onTap: () => context.push('/transfer'),
                ),
                const Divider(height: 1, indent: 68, endIndent: 16),
                _TransferHubRow(
                  icon: Icons.south_west_rounded,
                  title: 'Receive Money',
                  subtitle: 'View masked number, reveal, copy or share',
                  onTap: () => context.push('/receive'),
                ),
                const Divider(height: 1, indent: 68, endIndent: 16),
                _TransferHubRow(
                  icon: Icons.receipt_long_outlined,
                  title: 'Pay Bills',
                  subtitle: 'Electricity, water, internet, and services',
                  onTap: () => context.push('/bills'),
                ),
                const Divider(height: 1, indent: 68, endIndent: 16),
                _TransferHubRow(
                  icon: Icons.phone_android_rounded,
                  title: 'Airtime',
                  subtitle: 'MTN, Telecel, and AT (fee-free)',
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

class _TransferHubRow extends StatelessWidget {
  const _TransferHubRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: scheme.onPrimaryContainer, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
