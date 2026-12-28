import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/widgets/ember_floating_dock.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';
import 'package:ember_bank/features/history/history_screen.dart';
import 'package:ember_bank/features/home/home_screen.dart';
import 'package:ember_bank/features/payments/transfers_tab_screen.dart';
import 'package:ember_bank/features/settings/settings_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  late int _index;
  late final Set<int> _visitedTabs;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _visitedTabs = {_index};
  }

  void _goToTab(int index) => setState(() {
        _index = index;
        _visitedTabs.add(index);
      });

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final pages = [
      _visitedTabs.contains(0)
          ? HomeScreen(onSelectTab: _goToTab)
          : const SizedBox.shrink(),
      _visitedTabs.contains(1)
          ? const TransfersTabScreen()
          : const SizedBox.shrink(),
      _visitedTabs.contains(2)
          ? const HistoryScreen()
          : const SizedBox.shrink(),
      _visitedTabs.contains(3)
          ? const SettingsScreen()
          : const SizedBox.shrink(),
    ];

    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          IndexedStack(index: _index, children: pages),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: EmberFloatingDock(
              selectedIndex: _index,
              onSelected: _goToTab,
              reduceTransparency: auth.reduceTransparency,
              reduceMotion: auth.reduceMotion,
            ),
          ),
        ],
      ),
    );
  }
}
