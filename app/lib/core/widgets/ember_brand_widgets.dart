import 'package:flutter/material.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';

/// Official Ember Bank emblem + wordmark + tagline header.
/// Preserves the supplied official logo assets without redesign or distortion.
class EmberBrandHeader extends StatelessWidget {
  const EmberBrandHeader({
    super.key,
    this.onDark = false,
    this.markHeight = 68,
    this.wordmarkSize = 32,
    this.showTagline = true,
  });

  final bool onDark;
  final double markHeight;
  final double wordmarkSize;
  final bool showTagline;

  @override
  Widget build(BuildContext context) {
    final isDark = onDark || Theme.of(context).brightness == Brightness.dark;
    final markAsset = isDark
        ? 'assets/images/ember-mark-on-dark.png'
        : 'assets/images/ember-logo-mark.png';
    final emberColor = isDark ? Colors.white : EmberColors.brandNavy;
    final bankColor = isDark ? const Color(0xFFFF8C1A) : const Color(0xFFF05A00);
    final taglineColor = isDark
        ? Colors.white.withValues(alpha: 0.90)
        : EmberColors.brandNavy;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          markAsset,
          height: markHeight,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        ),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Ember',
                style: TextStyle(
                  color: emberColor,
                  fontSize: wordmarkSize,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  height: 1.05,
                ),
              ),
              TextSpan(
                text: ' Bank',
                style: TextStyle(
                  color: bankColor,
                  fontSize: wordmarkSize,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  height: 1.05,
                ),
              ),
            ],
          ),
          textAlign: TextAlign.center,
        ),
        if (showTagline) ...[
          const SizedBox(height: 4),
          Text(
            'BANK  •  SAVE  •  GROW',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: taglineColor,
              fontSize: wordmarkSize * 0.34,
              fontWeight: FontWeight.w700,
              letterSpacing: 2.2,
            ),
          ),
        ],
      ],
    );
  }
}

/// Shared diagonal wave backdrop matching Keyframes 00:02–00:03 of the supplied
/// Ember Bank opening animation video (top-left sweeping royal-blue curve +
/// bottom-right sweeping ember-orange curve on frost white or midnight navy).
class EmberWaveAuthScaffold extends StatelessWidget {
  const EmberWaveAuthScaffold({
    super.key,
    required this.child,
    this.appBar,
  });

  final Widget child;
  final PreferredSizeWidget? appBar;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? EmberColors.darkBg : const Color(0xFFF7FAFF),
      extendBodyBehindAppBar: true,
      appBar: appBar,
      body: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: CustomPaint(
              painter: EmberAuthWavePainter(isDark: isDark),
              child: const SizedBox.expand(),
            ),
          ),
          SafeArea(child: child),
        ],
      ),
    );
  }
}

/// Paints the signature Ember Bank sweeping royal-blue (top-left) and
/// ember-orange (bottom-right) diagonal waves.
class EmberAuthWavePainter extends CustomPainter {
  const EmberAuthWavePainter({required this.isDark, this.intensity = 1.0});

  final bool isDark;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Subtle soft sky-blue ribbon behind the primary top-left curve
    final topRibbon = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.50, 0)
      ..quadraticBezierTo(w * 0.28, h * 0.09, w * 0.14, h * 0.16)
      ..quadraticBezierTo(w * 0.05, h * 0.21, 0, h * 0.25)
      ..close();
    canvas.drawPath(
      topRibbon,
      Paint()
        ..color = (isDark ? const Color(0xFF0B3FA8) : const Color(0xFF93C5FD))
            .withValues(alpha: (isDark ? 0.38 : 0.42) * intensity),
    );

    // Primary top-left sweeping royal-blue wave
    final topWave = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.38, 0)
      ..quadraticBezierTo(w * 0.20, h * 0.07, w * 0.09, h * 0.13)
      ..quadraticBezierTo(w * 0.03, h * 0.17, 0, h * 0.20)
      ..close();
    canvas.drawPath(
      topWave,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF021573).withValues(alpha: intensity),
            const Color(0xFF0150CF).withValues(alpha: intensity),
            const Color(0xFF1D7EF5).withValues(alpha: 0.92 * intensity),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w * 0.45, h * 0.24)),
    );

    // Subtle inner light-blue curve along the bottom-right corner
    final bottomGlow = Path()
      ..moveTo(w, h)
      ..lineTo(w * 0.46, h)
      ..quadraticBezierTo(w * 0.72, h * 0.91, w, h * 0.76)
      ..close();
    canvas.drawPath(
      bottomGlow,
      Paint()
        ..color = (isDark ? const Color(0xFF9A3412) : const Color(0xFFFDBA74))
            .withValues(alpha: (isDark ? 0.32 : 0.42) * intensity),
    );

    // Primary bottom-right sweeping ember-orange wave
    final bottomWave = Path()
      ..moveTo(w, h)
      ..lineTo(w * 0.58, h)
      ..quadraticBezierTo(w * 0.80, h * 0.92, w, h * 0.80)
      ..close();
    canvas.drawPath(
      bottomWave,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            const Color(0xFFFF9A1A).withValues(alpha: intensity),
            const Color(0xFFF05A00).withValues(alpha: intensity),
            const Color(0xFFD9480F).withValues(alpha: intensity),
          ],
        ).createShader(Rect.fromLTWH(w * 0.55, h * 0.78, w * 0.45, h * 0.22)),
    );
  }

  @override
  bool shouldRepaint(covariant EmberAuthWavePainter oldDelegate) {
    return oldDelegate.isDark != isDark || oldDelegate.intensity != intensity;
  }
}
