import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ember_bank/core/theme/glass_tokens.dart';

/// Fixed multi-orb radial-gradient backdrop behind every Ember Bank screen (VIS-01).
/// Uses pure RadialGradients (no blur filters). Stops drift and hides orbs when
/// reduce transparency or reduced motion is enabled (in-app or OS setting).
class EmberBackdrop extends StatefulWidget {
  const EmberBackdrop({
    super.key,
    required this.child,
    this.reduceTransparency = false,
    this.reduceMotion = false,
  });

  final Widget child;
  final bool reduceTransparency;
  final bool reduceMotion;

  static bool effectiveReduceTransparency(BuildContext context, bool inApp) {
    final mq = MediaQuery.maybeOf(context);
    return inApp || (mq?.highContrast ?? false);
  }

  static bool effectiveReduceMotion(BuildContext context, bool inApp) {
    final mq = MediaQuery.maybeOf(context);
    return inApp || (mq?.disableAnimations ?? false);
  }

  @override
  State<EmberBackdrop> createState() => _EmberBackdropState();
}

class _EmberBackdropState extends State<EmberBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: EmberGlassTokens.orbDriftDuration,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant EmberBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final reduceT = EmberBackdrop.effectiveReduceTransparency(
      context,
      widget.reduceTransparency,
    );
    final reduceM = EmberBackdrop.effectiveReduceMotion(
      context,
      widget.reduceMotion,
    );
    if (reduceT || reduceM) {
      if (_controller.isAnimating) _controller.stop();
      _controller.value = 0.0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduceT = EmberBackdrop.effectiveReduceTransparency(
      context,
      widget.reduceTransparency,
    );

    if (reduceT) {
      return ColoredBox(
        color: isDark
            ? EmberGlassTokens.darkBase
            : EmberGlassTokens.lightWashBottom,
        child: widget.child,
      );
    }

    final orbs = isDark ? EmberGlassTokens.darkOrbs : EmberGlassTokens.lightOrbs;

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: isDark ? EmberGlassTokens.darkBase : null,
              gradient: isDark
                  ? null
                  : const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        EmberGlassTokens.lightWashTop,
                        EmberGlassTokens.lightWashBottom,
                      ],
                    ),
            ),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final angle = _controller.value * 2 * math.pi;
                return CustomPaint(
                  painter: _OrbBackdropPainter(orbs: orbs, angle: angle),
                  child: const SizedBox.expand(),
                );
              },
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _OrbBackdropPainter extends CustomPainter {
  const _OrbBackdropPainter({
    required this.orbs,
    required this.angle,
  });

  final List<(Color, double, double, Alignment)> orbs;
  final double angle;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < orbs.length; i++) {
      final (color, alpha, diameter, alignment) = orbs[i];
      final phase = angle + i * 1.3;
      final dx = math.sin(phase) * EmberGlassTokens.orbDriftAmplitude;
      final dy = math.cos(phase * 0.8) * EmberGlassTokens.orbDriftAmplitude;
      final center = alignment.alongSize(size) + Offset(dx, dy);
      final radius = diameter * 0.72;
      final rect = Rect.fromCircle(center: center, radius: radius);
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.45),
            color.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect);
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _OrbBackdropPainter oldDelegate) {
    return oldDelegate.angle != angle || oldDelegate.orbs != orbs;
  }
}
