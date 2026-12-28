import 'package:flutter/material.dart';

enum GlassLevel { level1, level2, level3 }

/// Central theme tokens for Ember Bank backdrop, glass levels, and floating dock,
/// aligned with the official Royal Navy + Electric Cobalt + Ember Orange identity.
class EmberGlassTokens {
  const EmberGlassTokens._();

  // Backdrop base colours (VIS-01)
  static const Color lightWashTop = Color(0xFFEEF4FF);
  static const Color lightWashBottom = Color(0xFFF6F8FC);
  static const Color darkBase = Color(0xFF060B1E);

  // Light orbs: cool royal/sky blues with subtle bottom-right ember glow
  static const List<(Color, double, double, Alignment)> lightOrbs = [
    (Color(0xFF3B82F6), 0.24, 300, Alignment(0.95, -0.82)),
    (Color(0xFF60A5FA), 0.26, 270, Alignment(-0.92, -0.45)),
    (Color(0xFF1D4ED8), 0.16, 280, Alignment(0.90, 0.08)),
    (Color(0xFF93C5FD), 0.28, 250, Alignment(-0.88, 0.52)),
    (Color(0xFFFB923C), 0.20, 270, Alignment(0.88, 0.90)),
  ];

  // Dark orbs: deep cobalt/navy with subtle ember warmth
  static const List<(Color, double, double, Alignment)> darkOrbs = [
    (Color(0xFF0162E4), 0.34, 300, Alignment(0.95, -0.80)),
    (Color(0xFF1E3A8A), 0.44, 270, Alignment(-0.90, -0.42)),
    (Color(0xFF0A2A9E), 0.38, 280, Alignment(0.88, 0.12)),
    (Color(0xFFE8590C), 0.22, 260, Alignment(-0.85, 0.72)),
  ];

  static const Duration orbDriftDuration = Duration(seconds: 40);
  static const double orbDriftAmplitude = 8.0;

  // Noise overlay (VIS-02)
  static const double noiseOpacity = 0.018;
  static const double noiseOpacityLight = 0.014;
  static const double noiseOpacityDark = 0.024;
  static const String noiseAsset = 'assets/images/glass-noise.png';

  // Top inner highlight (VIS-02)
  static const double topHighlightLightAlpha = 0.72;
  static const double topHighlightDarkAlpha = 0.22;

  // Level 3 glare, ember accent & solid fallback (VIS-02, VIS-07)
  static const double level3GlareAlpha = 0.10;
  static const double level3GlareRadius = 115.0;
  static const Color level3EmberWhisper = Color(0xFFFF7A00);
  static const Color level3SolidStart = Color(0xFF061666);
  static const Color level3SolidEnd = Color(0xFF0A2A9E);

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
    final colors = switch ((level, isDark)) {
      (GlassLevel.level1, false) => [
          Colors.white.withValues(alpha: 0.82),
          Colors.white.withValues(alpha: 0.68),
        ],
      (GlassLevel.level1, true) => [
          const Color(0xFF0E1736).withValues(alpha: 0.78),
          const Color(0xFF0E1736).withValues(alpha: 0.66),
        ],
      (GlassLevel.level2, false) => [
          Colors.white.withValues(alpha: 0.86),
          Colors.white.withValues(alpha: 0.74),
        ],
      (GlassLevel.level2, true) => [
          const Color(0xFF0E1736).withValues(alpha: 0.84),
          const Color(0xFF0E1736).withValues(alpha: 0.72),
        ],
      // Balance card & PIN total box — Deep Royal Navy -> Electric Cobalt
      (GlassLevel.level3, false) => [
          const Color(0xFF05135C).withValues(alpha: 0.95),
          const Color(0xFF0A2A9E).withValues(alpha: 0.94),
          const Color(0xFF0155CC).withValues(alpha: 0.92),
        ],
      (GlassLevel.level3, true) => [
          const Color(0xFF040F4A).withValues(alpha: 0.96),
          const Color(0xFF082285).withValues(alpha: 0.94),
          const Color(0xFF0150BF).withValues(alpha: 0.92),
        ],
    };
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
    );
  }

  static LinearGradient edgeGradient(GlassLevel level, {bool isDark = false}) {
    final (double startAlpha, double endAlpha) = switch ((level, isDark)) {
      (GlassLevel.level1, false) => (0.85, 0.24),
      (GlassLevel.level2, false) => (0.90, 0.28),
      (GlassLevel.level3, false) => (0.38, 0.12),
      (GlassLevel.level1, true) => (0.22, 0.06),
      (GlassLevel.level2, true) => (0.26, 0.08),
      (GlassLevel.level3, true) => (0.28, 0.08),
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
      GlassLevel.level1 => (8.0, 22.0, 0.10, 0.36),
      GlassLevel.level2 => (14.0, 32.0, 0.14, 0.46),
      GlassLevel.level3 => (16.0, 36.0, 0.24, 0.52),
    };
    return [
      BoxShadow(
        offset: Offset(0, offsetY),
        blurRadius: blur,
        color: isDark
            ? Colors.black.withValues(alpha: darkAlpha)
            : const Color(0xFF0A2484).withValues(alpha: lightAlpha),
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
  static const Color dockActiveInkLight = Color(0xFF0A2484);
  static const Color dockActiveInkDark = Color(0xFF7BB4FF);
}
