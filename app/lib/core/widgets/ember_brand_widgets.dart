import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    final overlay =
        isDark ? EmberTheme.darkOverlayStyle : EmberTheme.lightOverlayStyle;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: Scaffold(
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
    // (starts below the top status-bar band in light mode so dark status-bar
    // clock & carrier icons remain 100% legible on frost-white #F7FAFF).
    final topStartY = isDark ? 0.0 : 34.0;
    final topRibbon = Path()
      ..moveTo(0, topStartY)
      ..lineTo(w * 0.44, topStartY)
      ..quadraticBezierTo(w * 0.24, topStartY + h * 0.08, w * 0.12, topStartY + h * 0.14)
      ..quadraticBezierTo(w * 0.04, topStartY + h * 0.19, 0, topStartY + h * 0.22)
      ..close();
    canvas.drawPath(
      topRibbon,
      Paint()
        ..color = (isDark ? const Color(0xFF0B3FA8) : const Color(0xFF93C5FD))
            .withValues(alpha: (isDark ? 0.36 : 0.34) * intensity),
    );

    // Primary top-left sweeping royal-blue wave
    final topWave = Path()
      ..moveTo(0, topStartY)
      ..lineTo(w * 0.32, topStartY)
      ..quadraticBezierTo(w * 0.17, topStartY + h * 0.06, w * 0.08, topStartY + h * 0.11)
      ..quadraticBezierTo(w * 0.03, topStartY + h * 0.15, 0, topStartY + h * 0.18)
      ..close();
    canvas.drawPath(
      topWave,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF021573).withValues(alpha: (isDark ? 0.95 : 0.82) * intensity),
            const Color(0xFF0150CF).withValues(alpha: (isDark ? 0.92 : 0.78) * intensity),
            const Color(0xFF60A5FA).withValues(alpha: (isDark ? 0.75 : 0.55) * intensity),
          ],
        ).createShader(Rect.fromLTWH(0, topStartY, w * 0.40, h * 0.22)),
    );

    // Subtle inner warm glow along the bottom-right corner
    final bottomGlow = Path()
      ..moveTo(w, h)
      ..lineTo(w * 0.62, h)
      ..quadraticBezierTo(w * 0.82, h * 0.94, w, h * 0.82)
      ..close();
    canvas.drawPath(
      bottomGlow,
      Paint()
        ..color = (isDark ? const Color(0xFF9A3412) : const Color(0xFFFED7AA))
            .withValues(alpha: (isDark ? 0.28 : 0.42) * intensity),
    );

    // Primary bottom-right sweeping ember-orange wave (tucked cleanly into corner
    // so bottom actions and demo pill never collide on 360dp viewports)
    final bottomWave = Path()
      ..moveTo(w, h)
      ..lineTo(w * 0.72, h)
      ..quadraticBezierTo(w * 0.88, h * 0.95, w, h * 0.86)
      ..close();
    canvas.drawPath(
      bottomWave,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            const Color(0xFFFF9A1A).withValues(alpha: (isDark ? 0.85 : 0.78) * intensity),
            const Color(0xFFF05A00).withValues(alpha: (isDark ? 0.88 : 0.82) * intensity),
            const Color(0xFFD9480F).withValues(alpha: (isDark ? 0.90 : 0.85) * intensity),
          ],
        ).createShader(Rect.fromLTWH(w * 0.68, h * 0.84, w * 0.32, h * 0.16)),
    );
  }

  @override
  bool shouldRepaint(covariant EmberAuthWavePainter oldDelegate) {
    return oldDelegate.isDark != isDark || oldDelegate.intensity != intensity;
  }
}
