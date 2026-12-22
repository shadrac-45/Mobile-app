import 'package:flutter/material.dart';

enum GlassLevel { level1, level2, level3 }

/// Central theme tokens for Ember Bank backdrop, glass levels, and floating dock
/// (NB-UI-1.0 §4.2, §4.3, §4.6, §5.1–§5.4).
class EmberGlassTokens {
  const EmberGlassTokens._();

  // Backdrop base colours (VIS-01)
  static const Color lightWashTop = Color(0xFFFFF4EA);
  static const Color lightWashBottom = Color(0xFFF5F5F4);
  static const Color darkBase = Color(0xFF12100F);

  // Light orbs: (colour, alpha, diameter, alignment)
  static const List<(Color, double, double, Alignment)> lightOrbs = [
    (Color(0xFFFB923C), 0.55, 290, Alignment(0.95, -0.82)),
    (Color(0xFFFDBA74), 0.60, 260, Alignment(-0.92, -0.45)),
    (Color(0xFFF97316), 0.40, 280, Alignment(0.90, 0.08)),
    (Color(0xFFFDA4AF), 0.35, 250, Alignment(-0.88, 0.52)),
    (Color(0xFFDBE3DC), 0.50, 310, Alignment(0.85, 0.88)),
  ];

  // Dark orbs: (colour, alpha, diameter, alignment)
  static const List<(Color, double, double, Alignment)> darkOrbs = [
    (Color(0xFFC2410C), 0.45, 290, Alignment(0.95, -0.80)),
    (Color(0xFFEA580C), 0.35, 250, Alignment(-0.90, -0.42)),
    (Color(0xFF9A3412), 0.55, 280, Alignment(0.88, 0.12)),
    (Color(0xFF4C1D3A), 0.40, 270, Alignment(-0.85, 0.65)),
  ];

  static const Duration orbDriftDuration = Duration(seconds: 40);
  static const double orbDriftAmplitude = 8.0;

  // Noise overlay (VIS-02)
  static const double noiseOpacity = 0.035;
  static const String noiseAsset = 'assets/images/glass-noise.png';

  // Top inner highlight (VIS-02)
  static const double topHighlightLightAlpha = 0.70;
  static const double topHighlightDarkAlpha = 0.22;

  // Level 3 glare & solid fallback (VIS-02, VIS-07)
  // Glare softened from 0.24 to 0.10 to keep worst-pixel white text >= 4.5:1 (VIS-03).
  static const double level3GlareAlpha = 0.10;
  static const double level3GlareRadius = 110.0;
  static const Color level3SolidStart = Color(0xFF9E3208);
  static const Color level3SolidEnd = Color(0xFF6E240B);

  // Per-level recipe values (blur sigma, saturation factor)
  static double blurSigma(GlassLevel level) => switch (level) {
        GlassLevel.level1 => 24.0,
        GlassLevel.level2 => 32.0,
        GlassLevel.level3 => 30.0,
      };

  static double saturation(GlassLevel level) => switch (level) {
        GlassLevel.level1 => 1.70,
        GlassLevel.level2 => 1.80,
        GlassLevel.level3 => 1.70,
      };

  static LinearGradient tintGradient(GlassLevel level, {required bool isDark}) {
    // Opacities raised slightly from initial NB-UI-1.0 draft where worst-pixel
    // contrast dipped below 4.5:1 over bright orange orbs (per VIS-03 rule).
    final colors = switch ((level, isDark)) {
      (GlassLevel.level1, false) => [
          Colors.white.withValues(alpha: 0.78),
          Colors.white.withValues(alpha: 0.62),
        ],
      (GlassLevel.level1, true) => [
          const Color(0xFF1C1917).withValues(alpha: 0.72),
          const Color(0xFF1C1917).withValues(alpha: 0.60),
        ],
      (GlassLevel.level2, false) => [
          Colors.white.withValues(alpha: 0.84),
          Colors.white.withValues(alpha: 0.72),
        ],
      (GlassLevel.level2, true) => [
          const Color(0xFF1C1917).withValues(alpha: 0.80),
          const Color(0xFF1C1917).withValues(alpha: 0.68),
        ],
      (GlassLevel.level3, false) => [
          const Color(0xFFA33409).withValues(alpha: 0.94),
          const Color(0xFF8C2D0D).withValues(alpha: 0.92),
          const Color(0xFF6E240B).withValues(alpha: 0.90),
        ],
      (GlassLevel.level3, true) => [
          const Color(0xFFA33409).withValues(alpha: 0.95),
          const Color(0xFF8C2D0D).withValues(alpha: 0.93),
          const Color(0xFF6E240B).withValues(alpha: 0.91),
        ],
    };
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
    );
  }

  static LinearGradient edgeGradient(GlassLevel level) {
    final (double startAlpha, double endAlpha) = switch (level) {
      GlassLevel.level1 => (0.85, 0.15),
      GlassLevel.level2 => (0.90, 0.20),
      GlassLevel.level3 => (0.50, 0.10),
    };
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Colors.white.withValues(alpha: startAlpha),
        Colors.white.withValues(alpha: endAlpha),
      ],
    );
  }

  static List<BoxShadow> shadow(GlassLevel level, {required bool isDark}) {
    final (double offsetY, double blur, double lightAlpha, double darkAlpha) =
        switch (level) {
      GlassLevel.level1 => (8.0, 24.0, 0.14, 0.35),
      GlassLevel.level2 => (14.0, 36.0, 0.20, 0.45),
      GlassLevel.level3 => (16.0, 40.0, 0.32, 0.50),
    };
    return [
      BoxShadow(
        offset: Offset(0, offsetY),
        blurRadius: blur,
        color: isDark
            ? Colors.black.withValues(alpha: darkAlpha)
            : const Color(0xFFEA580C).withValues(alpha: lightAlpha),
      ),
    ];
  }

  // Floating dock geometry (VIS-04 to VIS-06)
  static const double dockHeight = 68.0;
  static const double dockRadius = 34.0;
  static const double dockBottomGap = 12.0;
  static const double dockHorizontalInset = 16.0;
  static const double dockPillRadius = 24.0;
  static const double dockPillHeight = 56.0;
  static const Duration dockPillDuration = Duration(milliseconds: 220);
  static const double dockBottomClearance = dockHeight + 24.0;
  static const Color dockActiveInkLight = Color(0xFF9A3412);
  static const Color dockActiveInkDark = Color(0xFFFB923C);
}
