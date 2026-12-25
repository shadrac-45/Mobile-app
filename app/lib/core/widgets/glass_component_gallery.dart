import 'package:flutter/material.dart';
import 'package:ember_bank/core/theme/glass_tokens.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_backdrop.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';

/// Component gallery showcasing all three Ember Bank glass levels over the
/// multi-orb backdrop (used for Part B evidence screenshots).
class GlassComponentGallery extends StatelessWidget {
  const GlassComponentGallery({
    super.key,
    this.reduceTransparency = false,
    this.reduceMotion = true,
  });

  final bool reduceTransparency;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? EmberColors.darkInk : EmberColors.lightInk;
    final ink2 = isDark ? EmberColors.darkInk2 : EmberColors.lightInk2;

    return EmberBackdrop(
      reduceTransparency: reduceTransparency,
      reduceMotion: reduceMotion,
      child: Scaffold(
        appBar: AppBar(title: const Text('Glass Component Gallery')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            EmberGlassSurface(
              level: GlassLevel.level1,
              borderRadius: 18,
              padding: const EdgeInsets.all(18),
              reduceTransparency: reduceTransparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Glass Level 1',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Quick tiles, alert panel, info panels · Blur 24 · Sat 170%',
                    style: TextStyle(fontSize: 14, color: ink2),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            EmberGlassSurface(
              level: GlassLevel.level2,
              borderRadius: 24,
              padding: const EdgeInsets.all(18),
              reduceTransparency: reduceTransparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Glass Level 2',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Bottom dock, dialogs, bottom sheets · Blur 32 · Sat 180%',
                    style: TextStyle(fontSize: 14, color: ink2),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            EmberGlassSurface(
              level: GlassLevel.level3,
              borderRadius: 22,
              padding: const EdgeInsets.all(20),
              reduceTransparency: reduceTransparency,
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Glass Level 3',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Balance card, PIN total box · Blur 30 · Sat 170%',
                    style: TextStyle(fontSize: 14, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
