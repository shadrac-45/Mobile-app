import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:ember_bank/core/theme/glass_tokens.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_backdrop.dart';

/// Builds a 4x5 RGB saturation color matrix matching standard luminance weights.
List<double> _saturationMatrix(double s) {
  final inv = 1.0 - s;
  const r = 0.2126;
  const g = 0.7152;
  const b = 0.0722;
  final sr = r * inv;
  final sg = g * inv;
  final sb = b * inv;
  return [
    sr + s, sg, sb, 0, 0,
    sr, sg + s, sb, 0, 0,
    sr, sg, sb + s, 0, 0,
    0, 0, 0, 1, 0,
  ];
}

/// Reusable 5-layer + noise glass surface widget (NB-UI-1.0 §4.3, VIS-02, VIS-07, VIS-08).
///
/// Always wrapped in a [RepaintBoundary] with its shadow placed outside [ClipRRect].
/// Switches to solid opaque fallback when reduce transparency is enabled
/// (either via in-app setting or OS high-contrast setting).
class EmberGlassSurface extends StatelessWidget {
  const EmberGlassSurface({
    super.key,
    required this.level,
    required this.child,
    this.borderRadius = 20.0,
    this.padding,
    this.reduceTransparency = false,
    this.enableBlur = true,
  });

  final GlassLevel level;
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final bool reduceTransparency;

  /// Allows keeping total live [BackdropFilter] layers per screen <= 4 (VIS-08).
  final bool enableBlur;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduceT = EmberBackdrop.effectiveReduceTransparency(
      context,
      reduceTransparency,
    );
    final radius = BorderRadius.circular(borderRadius);
    final paddedChild = padding != null
        ? Padding(padding: padding!, child: child)
        : child;

    if (reduceT) {
      final isLevel3 = level == GlassLevel.level3;
      return RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            color: isLevel3
                ? null
                : (isDark ? EmberColors.darkSurface : EmberColors.lightSurface),
            gradient: isLevel3
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      EmberGlassTokens.level3SolidStart,
                      EmberGlassTokens.level3SolidEnd,
                    ],
                  )
                : null,
            border: Border.all(
              color: isLevel3
                  ? Colors.white.withValues(alpha: 0.20)
                  : (isDark ? EmberColors.darkLine : EmberColors.lightLine),
              width: 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: paddedChild,
          ),
        ),
      );
    }

    final sigma = EmberGlassTokens.blurSigma(level);
    final sat = EmberGlassTokens.saturation(level);
    final filter = ui.ImageFilter.compose(
      outer: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      inner: ui.ColorFilter.matrix(_saturationMatrix(sat)),
    );

    final contentStack = Stack(
      fit: StackFit.passthrough,
      children: [
        // Layer 2: diagonal tint fill (+ level 3 corner glare)
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: EmberGlassTokens.tintGradient(level, isDark: isDark),
            ),
            child: level == GlassLevel.level3
                ? Stack(
                    children: [
                      // Soft top-left specular glare
                      Align(
                        alignment: Alignment.topLeft,
                        child: IgnorePointer(
                          child: Container(
                            width: EmberGlassTokens.level3GlareRadius * 1.4,
                            height: EmberGlassTokens.level3GlareRadius * 1.1,
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: Alignment.topLeft,
                                radius: 1.0,
                                colors: [
                                  Colors.white.withValues(
                                    alpha: EmberGlassTokens.level3GlareAlpha,
                                  ),
                                  Colors.white.withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Subtle bottom-right ember glow echoing the official icon badge
                      Align(
                        alignment: Alignment.bottomRight,
                        child: IgnorePointer(
                          child: Container(
                            width: 150,
                            height: 110,
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: Alignment.bottomRight,
                                radius: 1.0,
                                colors: [
                                  EmberGlassTokens.level3EmberWhisper
                                      .withValues(alpha: 0.22),
                                  EmberGlassTokens.level3EmberWhisper
                                      .withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : null,
          ),
        ),
        // Layer 5: subtle monochrome noise texture
        Positioned.fill(
          child: IgnorePointer(
            child: Opacity(
              opacity: isDark
                  ? EmberGlassTokens.noiseOpacityDark
                  : EmberGlassTokens.noiseOpacityLight,
              child: const Image(
                image: AssetImage(EmberGlassTokens.noiseAsset),
                repeat: ImageRepeat.repeat,
                fit: BoxFit.none,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
        ),
        // Layer 4: 1 px inner top edge highlight
        Positioned(
          top: 0,
          left: borderRadius * 0.4,
          right: borderRadius * 0.4,
          height: 1,
          child: IgnorePointer(
            child: ColoredBox(
              color: Colors.white.withValues(
                alpha: isDark
                    ? EmberGlassTokens.topHighlightDarkAlpha
                    : EmberGlassTokens.topHighlightLightAlpha,
              ),
            ),
          ),
        ),
        // Layer 3: 1 px gradient rim edge
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _GradientEdgePainter(
                radius: borderRadius,
                gradient: EmberGlassTokens.edgeGradient(level, isDark: isDark),
              ),
            ),
          ),
        ),
        paddedChild,
      ],
    );

    final shadows = EmberGlassTokens.shadow(level, isDark: isDark);
    return RepaintBoundary(
      child: CustomPaint(
        painter: _OuterOnlyShadowPainter(
          radius: borderRadius,
          shadows: shadows,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: enableBlur
              ? BackdropFilter(filter: filter, child: contentStack)
              : contentStack,
        ),
      ),
    );
  }
}

/// Paints soft blurred shadows ONLY outside the glass rounded rectangle so
/// translucent surfaces never show a sharp solid shadow box underneath.
class _OuterOnlyShadowPainter extends CustomPainter {
  const _OuterOnlyShadowPainter({
    required this.radius,
    required this.shadows,
  });

  final double radius;
  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final clipPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(64))
      ..addRRect(rrect);

    canvas.save();
    canvas.clipPath(clipPath);
    for (final s in shadows) {
      final paint = Paint()
        ..color = s.color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s.blurRadius * 0.5);
      canvas.drawRRect(rrect.shift(s.offset), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OuterOnlyShadowPainter oldDelegate) {
    return oldDelegate.radius != radius || oldDelegate.shadows != shadows;
  }
}

class _GradientEdgePainter extends CustomPainter {
  const _GradientEdgePainter({
    required this.radius,
    required this.gradient,
  });

  final double radius;
  final LinearGradient gradient;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      Radius.circular(radius),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = gradient.createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _GradientEdgePainter oldDelegate) {
    return oldDelegate.radius != radius || oldDelegate.gradient != gradient;
  }
}

/// Shows a dialog styled with Glass level 2 (NB-UI-1.0 §4.4).
Future<T?> showEmberGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool reduceTransparency = false,
}) {
  return showDialog<T>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.36),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: EmberGlassSurface(
        level: GlassLevel.level2,
        borderRadius: 24,
        reduceTransparency: reduceTransparency,
        child: builder(ctx),
      ),
    ),
  );
}

/// Shows a modal bottom sheet styled with Glass level 2 (NB-UI-1.0 §4.4).
Future<T?> showEmberGlassBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useSafeArea = true,
  bool reduceTransparency = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    elevation: 0,
    isScrollControlled: isScrollControlled,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    useSafeArea: useSafeArea,
    builder: (ctx) => EmberGlassSurface(
      level: GlassLevel.level2,
      borderRadius: 24,
      reduceTransparency: reduceTransparency,
      child: builder(ctx),
    ),
  );
}
