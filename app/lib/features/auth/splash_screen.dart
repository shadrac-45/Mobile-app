import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_brand_widgets.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';

/// Choreographed Ember Bank opening animation reproducing the 4-stage sequence
/// from the supplied animation reference (`animation_for_login.mp4`):
///   0.00–0.38 (00:00): Deep royal-blue backdrop with glowing orbiting blue &
///                      ember-orange energy rings around the official mark.
///   0.34–0.72 (00:01): Rings dissolve into diagonal royal-blue silk waves and
///                      sweeping bottom-right ember wave; wordmark + tagline
///                      "BANK • SAVE • GROW" + amber flare line appear.
///   0.70–1.00 (00:02->00:03): Smooth frost-white diagonal reveal leaving the
///                      signature top-left blue & bottom-right ember waves,
///                      then seamless fade transition into Sign In (or Home).
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({
    super.key,
    this.debugStageProgress,
    this.autoNavigate = true,
  });

  /// Optional fixed progress (0.0..1.0) for deterministic screenshot tests.
  final double? debugStageProgress;
  final bool autoNavigate;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _navigated = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2700),
    );
    if (widget.debugStageProgress != null) {
      _ctrl.value = widget.debugStageProgress!.clamp(0.0, 1.0);
    }
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _navigateNext();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || widget.debugStageProgress != null) return;
    _started = true;
    final reduce =
        ref.read(authControllerProvider).reduceMotion ||
        MediaQuery.of(context).disableAnimations;
    if (reduce) {
      _ctrl.value = 1.0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _navigateNext());
    } else {
      _ctrl.forward();
    }
  }

  Future<void> _navigateNext() async {
    if (!widget.autoNavigate || _navigated || !mounted) return;
    // Ensure session restore finishes without artificially holding the splash.
    var auth = ref.read(authControllerProvider);
    if (!auth.initialized) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
      auth = ref.read(authControllerProvider);
    }
    _navigated = true;
    if (!mounted) return;
    context.go(auth.isAuthenticated ? '/home' : '/sign-in');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  double _interval(double t, double start, double end, [Curve curve = Curves.easeOutCubic]) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return curve.transform((t - start) / (end - start));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: const Color(0xFF030F5A),
      body: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = _ctrl.value;

          // Stage 1 (00:00): Mark pops in inside glowing dual orbiting rings
          final markScale = 0.72 + 0.28 * _interval(t, 0.0, 0.28, Curves.easeOutBack);
          final markOpacity = _interval(t, 0.0, 0.16, Curves.easeOut);
          final ringFadeIn = _interval(t, 0.0, 0.14);
          final ringFadeOut = 1.0 - _interval(t, 0.36, 0.56, Curves.easeInOut);
          final ringAlpha = (ringFadeIn * ringFadeOut).clamp(0.0, 1.0);

          // Stage 2 (00:01): Diagonal silk waves & wordmark + tagline enter
          final stage2In = _interval(t, 0.32, 0.58, Curves.easeOutCubic);
          final logoShiftY = -42.0 * stage2In - 18.0 * _interval(t, 0.72, 1.0);
          final wordmarkIn = _interval(t, 0.38, 0.60, Curves.easeOutCubic);
          final flareIn = _interval(t, 0.44, 0.62) * (1.0 - _interval(t, 0.72, 0.88));

          // Stage 3 -> 4 (00:02->00:03): Smooth frost-white diagonal reveal
          final revealToLogin = _interval(t, 0.70, 0.96, Curves.easeInOutCubic);

          return Stack(
            fit: StackFit.expand,
            children: [
              // Base deep royal-blue luminous backdrop (Stage 1 & 2)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.08),
                    radius: 0.95,
                    colors: const [
                      Color(0xFF0A39B8),
                      Color(0xFF041C7A),
                      Color(0xFF020C4B),
                    ],
                    stops: const [0.0, 0.52, 1.0],
                  ),
                ),
              ),

              // Flowing diagonal royal-blue silk ribbons & ember bottom wave (Stage 2)
              if (stage2In > 0)
                CustomPaint(
                  painter: _Stage2SilkWavesPainter(progress: stage2In),
                  child: const SizedBox.expand(),
                ),

              // Orbiting blue & ember-orange glowing energy rings (Stage 1)
              if (ringAlpha > 0.01)
                CustomPaint(
                  painter: _EnergyRingsPainter(
                    progress: t,
                    alpha: ringAlpha,
                  ),
                  child: const SizedBox.expand(),
                ),

              // Centerpiece: Official Ember Bank ribbon + wordmark + tagline
              Center(
                child: Transform.translate(
                  offset: Offset(0, logoShiftY),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Opacity(
                        opacity: markOpacity,
                        child: Transform.scale(
                          scale: markScale * (1.0 - 0.14 * revealToLogin),
                          child: SizedBox(
                            width: 148,
                            height: 148,
                            child: Image.asset(
                              'assets/images/ember-mark-on-dark.png',
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Opacity(
                        opacity: wordmarkIn * (1.0 - revealToLogin),
                        child: Transform.translate(
                          offset: Offset(0, 18 * (1.0 - wordmarkIn)),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: 'Ember',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 38,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.6,
                                      ),
                                    ),
                                    TextSpan(
                                      text: ' Bank',
                                      style: TextStyle(
                                        color: Color(0xFFFF8A1A),
                                        fontSize: 38,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.6,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'BANK  •  SAVE  •  GROW',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 3.0,
                                ),
                              ),
                              const SizedBox(height: 10),
                              // Subtle horizontal ember glow flare line (Keyframe 00:01)
                              Opacity(
                                opacity: flareIn,
                                child: Container(
                                  width: 190 * (0.4 + 0.6 * flareIn),
                                  height: 2.5,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(2),
                                    gradient: const LinearGradient(
                                      colors: [
                                        Colors.transparent,
                                        Color(0xFFFF9A1A),
                                        Color(0xFFFFFFFF),
                                        Color(0xFFFF7A00),
                                        Colors.transparent,
                                      ],
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFFFF7A00)
                                            .withValues(alpha: 0.7),
                                        blurRadius: 12,
                                        spreadRadius: 1,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Stage 3 -> 4 frost-white (or midnight-navy) reveal with final waves
              if (revealToLogin > 0.01)
                Opacity(
                  opacity: revealToLogin,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: isDark
                            ? EmberColors.darkBg
                            : const Color(0xFFF7FAFF),
                      ),
                      CustomPaint(
                        painter: EmberAuthWavePainter(isDark: isDark),
                        child: const SizedBox.expand(),
                      ),
                      const SafeArea(
                        child: Align(
                          alignment: Alignment(0, -0.58),
                          child: EmberBrandHeader(
                            markHeight: 74,
                            wordmarkSize: 32,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Paints the glowing orbiting cyan-blue & ember-orange energy arcs (Keyframe 00:00).
class _EnergyRingsPainter extends CustomPainter {
  const _EnergyRingsPainter({
    required this.progress,
    required this.alpha,
  });

  final double progress;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2 - 4);
    final baseR = math.min(size.width, size.height) * 0.31;
    final expand = 1.0 + math.max(0.0, progress - 0.34) * 0.9;
    final r = baseR * expand;

    // Soft ambient blue aura behind mark
    final auraPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF00A6FF).withValues(alpha: 0.28 * alpha),
          const Color(0xFF0162E4).withValues(alpha: 0.12 * alpha),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: r * 1.4));
    canvas.drawCircle(center, r * 1.4, auraPaint);

    final rect = Rect.fromCircle(center: center, radius: r);
    final rot = progress * math.pi * 2.2;

    // Thin outer luminous blue ring
    canvas.drawArc(
      rect.inflate(10),
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.34 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // Primary cyan-blue glowing comet arc
    canvas.drawArc(
      rect,
      rot,
      math.pi * 1.35,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: rot,
          endAngle: rot + math.pi * 1.35,
          colors: [
            Colors.transparent,
            const Color(0xFF0162E4).withValues(alpha: 0.85 * alpha),
            const Color(0xFF7DD3FC).withValues(alpha: alpha),
            Colors.white.withValues(alpha: alpha),
          ],
          stops: const [0.0, 0.45, 0.85, 1.0],
        ).createShader(rect)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    // Sharp core highlight along the blue arc
    canvas.drawArc(
      rect,
      rot + math.pi * 0.4,
      math.pi * 0.95,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.92 * alpha),
    );

    // Opposing ember-orange glowing comet arc
    final emberRect = rect.deflate(6);
    final emberAngle = -rot * 0.85 + math.pi * 0.72;
    canvas.drawArc(
      emberRect,
      emberAngle,
      math.pi * 0.72,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFF7A00).withValues(alpha: 0.90 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawArc(
      emberRect,
      emberAngle + math.pi * 0.25,
      math.pi * 0.45,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFFE5B4).withValues(alpha: 0.95 * alpha),
    );

    // Specular star flare dot at leading edge of blue arc
    final flarePos = Offset(
      center.dx + math.cos(rot + math.pi * 1.35) * r,
      center.dy + math.sin(rot + math.pi * 1.35) * r,
    );
    canvas.drawCircle(
      flarePos,
      8,
      Paint()
        ..color = const Color(0xFF7DD3FC).withValues(alpha: 0.85 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawCircle(
      flarePos,
      2.6,
      Paint()..color = Colors.white.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(covariant _EnergyRingsPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.alpha != alpha;
  }
}

/// Paints the sweeping diagonal royal-blue silk ribbons & ember bottom wave (Keyframe 00:01).
class _Stage2SilkWavesPainter extends CustomPainter {
  const _Stage2SilkWavesPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final slide = (1.0 - progress) * h * 0.16;

    // Diagonal bright cobalt silk band upper-left -> middle-right
    final band1 = Path()
      ..moveTo(0, h * 0.22)
      ..quadraticBezierTo(w * 0.45, h * 0.02, w, h * 0.18)
      ..lineTo(w, h * 0.56)
      ..quadraticBezierTo(w * 0.48, h * 0.36, 0, h * 0.62)
      ..close();
    canvas.drawPath(
      band1,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF0A43CF).withValues(alpha: 0.42 * progress),
            const Color(0xFF0162E4).withValues(alpha: 0.56 * progress),
            const Color(0xFF061B70).withValues(alpha: 0.15 * progress),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // Secondary bright crest curving behind the emblem
    final crest = Path()
      ..moveTo(0, h * 0.72)
      ..quadraticBezierTo(w * 0.55, h * 0.42, w, h * 0.52)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      crest,
      Paint()
        ..color = const Color(0xFF04145C).withValues(alpha: 0.55 * progress),
    );

    // Sweeping ember-orange wave entering from bottom-right
    canvas.save();
    canvas.translate(0, slide);
    final emberGlow = Path()
      ..moveTo(w * 0.18, h)
      ..quadraticBezierTo(w * 0.62, h * 0.85, w, h * 0.66)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      emberGlow,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            const Color(0xFFFF7A00).withValues(alpha: 0.55 * progress),
            const Color(0xFFFFB020).withValues(alpha: 0.40 * progress),
          ],
        ).createShader(Rect.fromLTWH(w * 0.18, h * 0.65, w * 0.82, h * 0.35)),
    );

    final emberWave = Path()
      ..moveTo(w * 0.30, h)
      ..quadraticBezierTo(w * 0.68, h * 0.86, w, h * 0.71)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      emberWave,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            Color(0xFFE8590C),
            Color(0xFFFF7A00),
            Color(0xFFFFA91A),
          ],
        ).createShader(Rect.fromLTWH(w * 0.30, h * 0.70, w * 0.70, h * 0.30)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _Stage2SilkWavesPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
