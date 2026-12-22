import 'package:flutter/material.dart';

class NovaColors {
  const NovaColors._();

  static const Color brand = Color(0xFFC2410C);
  static const Color accent = Color(0xFFEA580C);
  static const Color brandTint = Color(0xFFFFEDD5);
  static const Color brandInk = Color(0xFF9A3412);
  static const Color welcomeSage = Color(0xFFDBE3DC);
  static const Color pendingSlate = Color(0xFF1D4ED8);

  static const Color lightBg = Color(0xFFF5F5F4);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurface2 = Color(0xFFEFEDEB);
  static const Color lightInk = Color(0xFF1C1917);
  static const Color lightInk2 = Color(0xFF44403C);
  static const Color lightLine = Color(0xFFE7E5E4);

  static const Color darkBg = Color(0xFF12100E);
  static const Color darkSurface = Color(0xFF1C1917);
  static const Color darkSurface2 = Color(0xFF292524);
  static const Color darkInk = Color(0xFFFAFAF9);
  static const Color darkInk2 = Color(0xFFC4BDB7);
  static const Color darkLine = Color(0xFF2F2A27);

  static const Color successInk = Color(0xFF166534);
  static const Color successInkDark = Color(0xFF86EFAC);
  static const Color successBg = Color(0xFFDCFCE7);
  static const Color pendingInk = Color(0xFF1D4ED8);
  static const Color pendingInkDark = Color(0xFF93C5FD);
  static const Color pendingBg = Color(0xFFDBEAFE);
  static const Color failedInk = Color(0xFFB91C1C);
  static const Color failedInkDark = Color(0xFFFCA5A5);
  static const Color failedBg = Color(0xFFFEE2E2);
  static const Color warnInk = Color(0xFF92400E);
  static const Color warnBg = Color(0xFFFEF3C7);
}

class NovaTheme {
  const NovaTheme._();

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: NovaColors.brand,
      onPrimary: Colors.white,
      primaryContainer: NovaColors.brandTint,
      onPrimaryContainer: NovaColors.brandInk,
      secondary: NovaColors.accent,
      onSecondary: Colors.white,
      surface: NovaColors.lightSurface,
      onSurface: NovaColors.lightInk,
      onSurfaceVariant: NovaColors.lightInk2,
      outline: NovaColors.lightLine,
      error: NovaColors.failedInk,
      onError: Colors.white,
    );
    return _buildTheme(
      scheme: scheme,
      scaffoldBg: NovaColors.lightBg,
      cardColor: NovaColors.lightSurface,
      borderColor: NovaColors.lightLine,
      fillColor: NovaColors.lightSurface2,
    );
  }

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: NovaColors.accent,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFF431407),
      onPrimaryContainer: Color(0xFFFDBA74),
      secondary: NovaColors.brand,
      onSecondary: Colors.white,
      surface: NovaColors.darkSurface,
      onSurface: NovaColors.darkInk,
      onSurfaceVariant: NovaColors.darkInk2,
      outline: NovaColors.darkLine,
      error: Color(0xFFFCA5A5),
      onError: Color(0xFF450A0A),
    );
    return _buildTheme(
      scheme: scheme,
      scaffoldBg: NovaColors.darkBg,
      cardColor: NovaColors.darkSurface,
      borderColor: NovaColors.darkLine,
      fillColor: NovaColors.darkSurface2,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme scheme,
    required Color scaffoldBg,
    required Color cardColor,
    required Color borderColor,
    required Color fillColor,
  }) {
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
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.8),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor:
              scheme.brightness == Brightness.dark ? scheme.onSurface : NovaColors.brandInk,
          minimumSize: const Size.fromHeight(48),
          side: BorderSide(color: borderColor),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor:
              scheme.brightness == Brightness.dark
                  ? const Color(0xFFFB923C)
                  : NovaColors.brandInk,
        ),
      ),
      chipTheme: const ChipThemeData(
        selectedColor: NovaColors.brandInk,
        secondarySelectedColor: NovaColors.brandInk,
        secondaryLabelStyle: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        checkmarkColor: Colors.white,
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
        NovaColors.successBg,
        NovaColors.successInk,
        normalized,
      ),
      'PENDING' || 'PROCESSING' || 'IN_PROGRESS' || 'UNDER_REVIEW' => (
        NovaColors.pendingBg,
        NovaColors.pendingInk,
        normalized.replaceAll('_', ' '),
      ),
      'FAILED' || 'FROZEN' || 'REJECTED' => (
        NovaColors.failedBg,
        NovaColors.failedInk,
        normalized,
      ),
      _ => (
        NovaColors.warnBg,
        NovaColors.warnInk,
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
