import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Official Ember Bank colour system derived directly from the supplied logo
/// (Deep Royal Navy #02064F–#061666, Royal Banking Blue #0A2A9E,
/// Electric Cobalt #0162E4, Ember Flame Orange #E8590C–#FF7A00).
class EmberColors {
  const EmberColors._();

  // Primary Brand — Royal Banking Blue (trust, authority, security)
  static const Color brand = Color(0xFF0A2A9E);
  static const Color brandNavy = Color(0xFF061666);
  static const Color brandDeepest = Color(0xFF02064F);
  static const Color brandElectric = Color(0xFF0162E4);
  static const Color brandTint = Color(0xFFE8F0FE);
  static const Color brandInk = Color(0xFF0A2484);
  static const Color brandInkDark = Color(0xFF7BB4FF);

  // Secondary Brand Accent — Ember Flame Orange (energy, primary CTAs)
  static const Color accent = Color(0xFFE8590C);
  static const Color emberBright = Color(0xFFFF7A00);
  static const Color emberDeep = Color(0xFFD9480F);
  static const Color emberTint = Color(0xFFFFF3E6);
  static const Color welcomeSage = Color(0xFFF4F7FC);

  // Semantic status colours (distinct from brand orange/blue)
  static const Color pendingSlate = Color(0xFF334155);

  // Cool neutral light surfaces
  static const Color lightBg = Color(0xFFF4F7FC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurface2 = Color(0xFFEEF3FA);
  static const Color lightInk = Color(0xFF0B1536);
  static const Color lightInk2 = Color(0xFF465475);
  static const Color lightLine = Color(0xFFD8E2F0);
  static const Color lightDivider = Color(0xFFE3ECF7);

  // Midnight-navy dark surfaces
  static const Color darkBg = Color(0xFF070D24);
  static const Color darkSurface = Color(0xFF0E1736);
  static const Color darkSurface2 = Color(0xFF17234B);
  static const Color darkInk = Color(0xFFF8FAFC);
  static const Color darkInk2 = Color(0xFFA8B7D4);
  static const Color darkLine = Color(0xFF22315E);
  static const Color darkDivider = Color(0xFF1D2B54);

  // Semantic status foreground/background tokens
  static const Color successInk = Color(0xFF15803D);
  static const Color successInkDark = Color(0xFF86EFAC);
  static const Color successBg = Color(0xFFDCFCE7);
  static const Color pendingInk = Color(0xFF334155);
  static const Color pendingInkDark = Color(0xFFCBD5E1);
  static const Color pendingBg = Color(0xFFE2E8F0);
  static const Color failedInk = Color(0xFFB91C1C);
  static const Color failedInkDark = Color(0xFFFCA5A5);
  static const Color failedBg = Color(0xFFFEE2E2);
  static const Color warnInk = Color(0xFF92400E);
  static const Color warnBg = Color(0xFFFEF3C7);
}

class EmberTheme {
  const EmberTheme._();

  static const SystemUiOverlayStyle lightOverlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
  );

  static const SystemUiOverlayStyle darkOverlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
  );

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: EmberColors.brand,
      onPrimary: Colors.white,
      primaryContainer: EmberColors.brandTint,
      onPrimaryContainer: EmberColors.brandInk,
      secondary: EmberColors.accent,
      onSecondary: Colors.white,
      secondaryContainer: EmberColors.emberTint,
      onSecondaryContainer: Color(0xFF7C2D12),
      surface: EmberColors.lightSurface,
      onSurface: EmberColors.lightInk,
      onSurfaceVariant: EmberColors.lightInk2,
      outline: EmberColors.lightLine,
      outlineVariant: EmberColors.lightDivider,
      error: EmberColors.failedInk,
      onError: Colors.white,
    );
    return _buildTheme(
      scheme: scheme,
      cardColor: EmberColors.lightSurface,
      borderColor: EmberColors.lightLine,
      fillColor: const Color(0xFFF7FAFF),
      focusColor: EmberColors.brandElectric,
    );
  }

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: EmberColors.brandElectric,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFF102A6E),
      onPrimaryContainer: Color(0xFFD6E6FF),
      secondary: EmberColors.emberBright,
      onSecondary: Color(0xFF1A0900),
      secondaryContainer: Color(0xFF4A2008),
      onSecondaryContainer: Color(0xFFFFD8A8),
      surface: EmberColors.darkSurface,
      onSurface: EmberColors.darkInk,
      onSurfaceVariant: EmberColors.darkInk2,
      outline: EmberColors.darkLine,
      outlineVariant: EmberColors.darkDivider,
      error: EmberColors.failedInkDark,
      onError: Color(0xFF450A0A),
    );
    return _buildTheme(
      scheme: scheme,
      cardColor: EmberColors.darkSurface,
      borderColor: EmberColors.darkLine,
      fillColor: const Color(0xFF131E42),
      focusColor: EmberColors.brandInkDark,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme scheme,
    required Color cardColor,
    required Color borderColor,
    required Color fillColor,
    required Color focusColor,
  }) {
    final isDark = scheme.brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      // Transparent so EmberBackdrop (VIS-01) shows behind every screen.
      scaffoldBackgroundColor: Colors.transparent,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: isDark ? darkOverlayStyle : lightOverlayStyle,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: borderColor),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fillColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: isDark ? EmberColors.darkLine : const Color(0xFFC7D6EE),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: focusColor, width: 1.8),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: isDark ? EmberColors.brandInkDark : EmberColors.brandInk,
          minimumSize: const Size.fromHeight(48),
          side: BorderSide(
            color: isDark
                ? EmberColors.brandInkDark.withValues(alpha: 0.45)
                : const Color(0xFFB7C9E6),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: isDark ? EmberColors.brandInkDark : EmberColors.brandInk,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? EmberColors.darkSurface : EmberColors.lightSurface,
        selectedColor: isDark ? EmberColors.brandElectric : EmberColors.brandNavy,
        secondarySelectedColor:
            isDark ? EmberColors.brandElectric : EmberColors.brandNavy,
        side: BorderSide(
          color: isDark ? EmberColors.darkLine : EmberColors.lightLine,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        secondaryLabelStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        checkmarkColor: Colors.white,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: isDark ? EmberColors.brandInkDark : EmberColors.brand,
      ),
    );
  }
}

/// Pill-shaped Ember Flame Orange gradient button matching the official
/// Ember Bank login animation reference (`#FF8C1A -> #E04F00`).
class EmberGradientButton extends StatelessWidget {
  const EmberGradientButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.loading = false,
    this.height = 54,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final bool loading;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final showBrandGradient = enabled || loading;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(height / 2),
        gradient: showBrandGradient
            ? LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  const Color(0xFFF26400).withValues(alpha: loading ? 0.90 : 1.0),
                  const Color(0xFFD9480F).withValues(alpha: loading ? 0.90 : 1.0),
                  const Color(0xFFC23B06).withValues(alpha: loading ? 0.90 : 1.0),
                ],
              )
            : null,
        color: showBrandGradient
            ? null
            : Theme.of(context).colorScheme.outline.withValues(alpha: 0.65),
        boxShadow: showBrandGradient
            ? [
                BoxShadow(
                  color: const Color(0xFFD9480F).withValues(alpha: 0.24),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(height / 2),
          onTap: enabled ? onPressed : null,
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : DefaultTextStyle.merge(
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                      child: child,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final normalized = status.toUpperCase();
    final (Color bg, Color fg, String label) = switch (normalized) {
      'SUCCESSFUL' || 'COMPLETED' || 'RESOLVED' || 'ACTIVE' => (
        EmberColors.successBg,
        EmberColors.successInk,
        normalized,
      ),
      'PENDING' || 'PROCESSING' || 'IN_PROGRESS' || 'UNDER_REVIEW' => (
        EmberColors.pendingBg,
        EmberColors.pendingInk,
        normalized.replaceAll('_', ' '),
      ),
      'FAILED' || 'FROZEN' || 'REJECTED' => (
        EmberColors.failedBg,
        EmberColors.failedInk,
        normalized,
      ),
      _ => (
        EmberColors.warnBg,
        EmberColors.warnInk,
        normalized.replaceAll('_', ' '),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}
