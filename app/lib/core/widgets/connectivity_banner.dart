import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/network/network_monitor.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';

class ConnectivityBannerHost extends ConsumerWidget {
  const ConnectivityBannerHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(networkMonitorProvider);
    if (!status.showBanner) return child;

    final (Color bg, Color fg, IconData icon) = switch (status.phase) {
      ServerConnectionPhase.offline => (
        EmberColors.failedInk,
        Colors.white,
        Icons.wifi_off_rounded,
      ),
      ServerConnectionPhase.reconnecting => (
        EmberColors.brandNavy,
        Colors.white,
        Icons.sync_rounded,
      ),
      ServerConnectionPhase.serverUnavailable => (
        EmberColors.emberDeep,
        Colors.white,
        Icons.cloud_off_rounded,
      ),
      ServerConnectionPhase.connected => (
        EmberColors.successInk,
        Colors.white,
        Icons.lock_outline_rounded,
      ),
    };

    return Column(
      children: [
        Material(
          color: bg,
          child: SafeArea(
            bottom: false,
            child: Semantics(
              liveRegion: true,
              label: status.bannerMessage,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(icon, color: fg, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        status.bannerMessage,
                        style: TextStyle(
                          color: fg,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (status.phase ==
                        ServerConnectionPhase.serverUnavailable)
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: fg,
                          minimumSize: const Size(60, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: status.checking
                            ? null
                            : () => ref
                                .read(networkMonitorProvider.notifier)
                                .recheckServer(),
                        child: Text(
                          status.checking ? 'Checking…' : 'Retry',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}
