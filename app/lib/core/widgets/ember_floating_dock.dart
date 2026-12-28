import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ember_bank/core/theme/glass_tokens.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_backdrop.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';

class _DockItem {
  const _DockItem({
    required this.label,
    required this.regularIcon,
    required this.fillIcon,
  });

  final String label;
  final IconData regularIcon;
  final IconData fillIcon;
}

/// Floating glass level 2 capsule dock (NB-UI-1.0 §5, VIS-04 to VIS-07).
/// Uses Flutter's built-in Material Icons exclusively (see DEC-007 regarding
/// phosphor_flutter 2.1.0 incompatibility with Flutter 3.44 final class IconData);
/// does not use NavigationBar or BottomNavigationBar.
class EmberFloatingDock extends StatelessWidget {
  const EmberFloatingDock({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    this.reduceTransparency = false,
    this.reduceMotion = false,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool reduceTransparency;
  final bool reduceMotion;

  static const List<_DockItem> _items = [
    _DockItem(
      label: 'Home',
      regularIcon: Icons.home_outlined,
      fillIcon: Icons.home_rounded,
    ),
    _DockItem(
      label: 'Transfers',
      regularIcon: Icons.swap_horiz_outlined,
      fillIcon: Icons.swap_horiz_rounded,
    ),
    _DockItem(
      label: 'History',
      regularIcon: Icons.history_outlined,
      fillIcon: Icons.history_rounded,
    ),
    _DockItem(
      label: 'Profile',
      regularIcon: Icons.account_circle_outlined,
      fillIcon: Icons.account_circle_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduceT = EmberBackdrop.effectiveReduceTransparency(
      context,
      reduceTransparency,
    );
    final reduceM = EmberBackdrop.effectiveReduceMotion(context, reduceMotion);
    final animDuration = (reduceT || reduceM)
        ? Duration.zero
        : EmberGlassTokens.dockPillDuration;

    final activeInk = isDark
        ? EmberGlassTokens.dockActiveInkDark
        : EmberGlassTokens.dockActiveInkLight;
    final inactiveInk = isDark ? EmberColors.darkInk2 : EmberColors.lightInk2;
    final pillColor = isDark
        ? EmberColors.brandElectric.withValues(alpha: 0.26)
        : const Color(0xFFE0ECFF);

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final alignX = -1.0 + (selectedIndex * (2.0 / (_items.length - 1)));

    return Padding(
      padding: EdgeInsets.fromLTRB(
        EmberGlassTokens.dockHorizontalInset,
        0,
        EmberGlassTokens.dockHorizontalInset,
        EmberGlassTokens.dockBottomGap + bottomInset,
      ),
      child: SizedBox(
        height: EmberGlassTokens.dockHeight,
        child: EmberGlassSurface(
          level: GlassLevel.level2,
          borderRadius: EmberGlassTokens.dockRadius,
          reduceTransparency: reduceTransparency,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Stack(
              children: [
                // Sliding active pill (jumps instantly on reduce motion/transparency)
                AnimatedAlign(
                  key: const ValueKey('dock-active-pill'),
                  alignment: Alignment(alignX, 0),
                  duration: animDuration,
                  curve: Curves.easeOut,
                  child: FractionallySizedBox(
                    widthFactor: 1 / _items.length,
                    heightFactor: 1.0,
                    child: Container(
                      height: EmberGlassTokens.dockPillHeight,
                      decoration: BoxDecoration(
                        color: pillColor,
                        borderRadius: BorderRadius.circular(
                          EmberGlassTokens.dockPillRadius,
                        ),
                      ),
                    ),
                  ),
                ),
                // Four equal-width tappable tab slots
                Row(
                  children: [
                    for (var i = 0; i < _items.length; i++)
                      Expanded(
                        child: _DockTabSlot(
                          index: i,
                          total: _items.length,
                          item: _items[i],
                          selected: selectedIndex == i,
                          activeInk: activeInk,
                          inactiveInk: inactiveInk,
                          onTap: () {
                            HapticFeedback.lightImpact();
                            onSelected(i);
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DockTabSlot extends StatelessWidget {
  const _DockTabSlot({
    required this.index,
    required this.total,
    required this.item,
    required this.selected,
    required this.activeInk,
    required this.inactiveInk,
    required this.onTap,
  });

  final int index;
  final int total;
  final _DockItem item;
  final bool selected;
  final Color activeInk;
  final Color inactiveInk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? activeInk : inactiveInk;
    final semanticsLabel =
        '${item.label}, tab ${index + 1} of $total, ${selected ? 'selected' : 'not selected'}';

    return Semantics(
      label: semanticsLabel,
      selected: selected,
      button: true,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('dock-tab-${item.label.toLowerCase()}'),
        borderRadius: BorderRadius.circular(EmberGlassTokens.dockPillRadius),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? item.fillIcon : item.regularIcon,
                size: 24,
                color: fg,
              ),
              const SizedBox(height: 2),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.1,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: fg,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
