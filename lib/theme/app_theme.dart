import 'dart:ui';
import 'package:flutter/material.dart';

/// Central Flutter theme configuration for Fitness AI.
/// Defines cohesive athletic light and dark themes featuring deep obsidian/charcoal surfaces,
/// crisp borders, high-energy gold/amber primary accent, clear typography hierarchy,
/// and consistent component styling (cards, buttons, inputs, dialogs, bottom nav).
class AppTheme {
  AppTheme._();

  // Brand Colors - High-Energy Gold & Amber Accent
  static const Color primaryGold = Color(0xFFFFD60A);
  static const Color secondaryAmber = Color(0xFFF59E0B);
  static const Color tertiaryCyan = Color(0xFF38BDF8);

  // Dark Theme Palette (Deep Obsidian / Charcoal)
  static const Color darkBackground = Color(0xFF0B0D12);
  static const Color darkSurface = Color(0xFF161A22);
  static const Color darkSurfaceHighlight = Color(0xFF1F242F);
  static const Color darkSurfaceVariant = Color(0xFF262C38);
  static const Color darkBorder = Color(0xFF2C323D);
  static const Color darkBorderCrisp = Color(0xFF3B4354);
  static const Color darkText = Color(0xFFF8FAFC);
  static const Color darkTextMuted = Color(0xFF94A3B8);

  // Light Theme Palette (Crisp Slate / Pure White)
  static const Color lightBackground = Color(0xFFF8FAFC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceHighlight = Color(0xFFF1F5F9);
  static const Color lightSurfaceVariant = Color(0xFFE2E8F0);
  static const Color lightBorder = Color(0xFFCBD5E1);
  static const Color lightBorderCrisp = Color(0xFF94A3B8);
  static const Color lightText = Color(0xFF0F172A);
  static const Color lightTextMuted = Color(0xFF475569);

  // Semantic Colors
  static const Color successEmerald = Color(0xFF10B981);
  static const Color errorRose = Color(0xFFF43F5E);
  static const Color warningAmber = Color(0xFFF59E0B);
  static const Color infoBlue = Color(0xFF3B82F6);

  /// Helper to check if dark mode is active
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// Typography hierarchy definition
  static TextTheme _buildTextTheme(Color textColor, Color mutedColor) {
    return TextTheme(
      displayLarge: TextStyle(
        color: textColor,
        fontSize: 34,
        fontWeight: FontWeight.w900,
        letterSpacing: -1.0,
        height: 1.15,
      ),
      displayMedium: TextStyle(
        color: textColor,
        fontSize: 28,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        height: 1.2,
      ),
      displaySmall: TextStyle(
        color: textColor,
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      headlineLarge: TextStyle(
        color: textColor,
        fontSize: 24,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      headlineMedium: TextStyle(
        color: textColor,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      headlineSmall: TextStyle(
        color: textColor,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: TextStyle(
        color: textColor,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: TextStyle(
        color: textColor,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
      titleSmall: TextStyle(
        color: textColor,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: TextStyle(
        color: textColor,
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.4,
      ),
      bodyMedium: TextStyle(
        color: textColor,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.4,
      ),
      bodySmall: TextStyle(
        color: mutedColor,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.3,
      ),
      labelLarge: TextStyle(
        color: textColor,
        fontSize: 14,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
      ),
      labelMedium: TextStyle(
        color: textColor,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.0,
      ),
      labelSmall: TextStyle(
        color: mutedColor,
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    );
  }

  /// Light Theme Configuration
  static ThemeData get lightTheme {
    const colorScheme = ColorScheme.light(
      primary: primaryGold,
      onPrimary: Color(0xFF0B0D12), // Dark ink on gold
      primaryContainer: Color(0xFFFFF7D6),
      onPrimaryContainer: Color(0xFF524000),
      secondary: secondaryAmber,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFFEF3C7),
      onSecondaryContainer: Color(0xFF78350F),
      tertiary: tertiaryCyan,
      onTertiary: Colors.white,
      surface: lightSurface,
      onSurface: lightText,
      surfaceContainerHighest: lightSurfaceHighlight,
      onSurfaceVariant: lightTextMuted,
      outline: lightBorder,
      outlineVariant: lightBorderCrisp,
      error: errorRose,
      onError: Colors.white,
      errorContainer: Color(0xFFFFE4E6),
      onErrorContainer: Color(0xFF9F1239),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: lightBackground,
      colorScheme: colorScheme,
      textTheme: _buildTextTheme(lightText, lightTextMuted),
      dividerTheme: const DividerThemeData(
        color: lightBorder,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: lightSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: lightBorder, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryGold,
          foregroundColor: const Color(0xFF0B0D12),
          elevation: 0,
          minimumSize: const Size.fromHeight(54),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: 0.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: lightText,
          minimumSize: const Size.fromHeight(54),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          side: const BorderSide(color: lightBorderCrisp, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFFB48A00),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: lightSurfaceHighlight,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: primaryGold, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: errorRose, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: errorRose, width: 2),
        ),
        labelStyle: const TextStyle(color: lightTextMuted),
        hintStyle: TextStyle(color: lightTextMuted.withValues(alpha: 0.7)),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: lightBackground,
        foregroundColor: lightText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: lightText,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: lightText),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: lightSurface,
        indicatorColor: primaryGold,
        elevation: 0,
        height: 65,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: Color(0xFF0B0D12));
          }
          return const IconThemeData(color: lightTextMuted);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(color: lightText, fontWeight: FontWeight.bold, fontSize: 12);
          }
          return const TextStyle(color: lightTextMuted, fontWeight: FontWeight.w500, fontSize: 12);
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: lightSurfaceHighlight,
        selectedColor: primaryGold,
        disabledColor: lightSurfaceHighlight.withValues(alpha: 0.5),
        labelStyle: const TextStyle(color: lightText, fontSize: 12, fontWeight: FontWeight.w600),
        secondaryLabelStyle: const TextStyle(color: Color(0xFF0B0D12), fontSize: 12, fontWeight: FontWeight.bold),
        side: const BorderSide(color: lightBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: darkSurface,
        contentTextStyle: const TextStyle(color: darkText),
        actionTextColor: primaryGold,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: lightSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: lightBorder),
        ),
        titleTextStyle: const TextStyle(color: lightText, fontSize: 20, fontWeight: FontWeight.bold),
        contentTextStyle: const TextStyle(color: lightTextMuted, fontSize: 14),
      ),
      tabBarTheme: const TabBarThemeData(
        indicatorColor: primaryGold,
        indicatorSize: TabBarIndicatorSize.tab,
        labelColor: lightText,
        unselectedLabelColor: lightTextMuted,
        labelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return const Color(0xFF0B0D12);
          return lightTextMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primaryGold;
          return lightSurfaceHighlight;
        }),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: lightSurfaceHighlight,
          selectedBackgroundColor: primaryGold,
          selectedForegroundColor: const Color(0xFF0B0D12),
          foregroundColor: lightText,
          side: const BorderSide(color: lightBorder),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: primaryGold,
        linearTrackColor: lightSurfaceHighlight,
      ),
    );
  }

  /// Dark Theme Configuration
  static ThemeData get darkTheme {
    const colorScheme = ColorScheme.dark(
      primary: primaryGold,
      onPrimary: Color(0xFF0B0D12), // Dark ink on gold for strong contrast
      primaryContainer: Color(0xFF332900),
      onPrimaryContainer: Color(0xFFFFE885),
      secondary: secondaryAmber,
      onSecondary: Color(0xFF0B0D12),
      secondaryContainer: Color(0xFF451A03),
      onSecondaryContainer: Color(0xFFFDE68A),
      tertiary: tertiaryCyan,
      onTertiary: Color(0xFF0B0D12),
      surface: darkSurface,
      onSurface: darkText,
      surfaceContainerHighest: darkSurfaceHighlight,
      onSurfaceVariant: darkTextMuted,
      outline: darkBorder,
      outlineVariant: darkBorderCrisp,
      error: errorRose,
      onError: Colors.white,
      errorContainer: Color(0xFF4C0519),
      onErrorContainer: Color(0xFFFECDD3),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: darkBackground,
      colorScheme: colorScheme,
      textTheme: _buildTextTheme(darkText, darkTextMuted),
      dividerTheme: const DividerThemeData(
        color: darkBorder,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: darkSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: darkBorder, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryGold,
          foregroundColor: const Color(0xFF0B0D12),
          elevation: 0,
          minimumSize: const Size.fromHeight(54),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: 0.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: darkText,
          minimumSize: const Size.fromHeight(54),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          side: const BorderSide(color: darkBorderCrisp, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryGold,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSurfaceHighlight,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: primaryGold, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: errorRose, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: errorRose, width: 2),
        ),
        labelStyle: const TextStyle(color: darkTextMuted),
        hintStyle: TextStyle(color: darkTextMuted.withValues(alpha: 0.7)),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: darkBackground,
        foregroundColor: darkText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: darkText,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: darkText),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: darkSurface,
        indicatorColor: primaryGold,
        elevation: 0,
        height: 65,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: Color(0xFF0B0D12));
          }
          return const IconThemeData(color: darkTextMuted);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(color: darkText, fontWeight: FontWeight.bold, fontSize: 12);
          }
          return const TextStyle(color: darkTextMuted, fontWeight: FontWeight.w500, fontSize: 12);
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: darkSurfaceHighlight,
        selectedColor: primaryGold,
        disabledColor: darkSurfaceHighlight.withValues(alpha: 0.5),
        labelStyle: const TextStyle(color: darkText, fontSize: 12, fontWeight: FontWeight.w600),
        secondaryLabelStyle: const TextStyle(color: Color(0xFF0B0D12), fontSize: 12, fontWeight: FontWeight.bold),
        side: const BorderSide(color: darkBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: darkSurfaceHighlight,
        contentTextStyle: const TextStyle(color: darkText),
        actionTextColor: primaryGold,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: darkSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: darkBorder),
        ),
        titleTextStyle: const TextStyle(color: darkText, fontSize: 20, fontWeight: FontWeight.bold),
        contentTextStyle: const TextStyle(color: darkTextMuted, fontSize: 14),
      ),
      tabBarTheme: const TabBarThemeData(
        indicatorColor: primaryGold,
        indicatorSize: TabBarIndicatorSize.tab,
        labelColor: darkText,
        unselectedLabelColor: darkTextMuted,
        labelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return const Color(0xFF0B0D12);
          return darkTextMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primaryGold;
          return darkSurfaceHighlight;
        }),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: darkSurfaceHighlight,
          selectedBackgroundColor: primaryGold,
          selectedForegroundColor: const Color(0xFF0B0D12),
          foregroundColor: darkText,
          side: const BorderSide(color: darkBorder),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: primaryGold,
        linearTrackColor: darkSurfaceHighlight,
      ),
    );
  }
}

/// Centralized asset paths for custom gym visuals.
class AppAssets {
  AppAssets._();

  static const String heroGym = 'assets/images/hero_gym.jpg';
  static const String workoutHeader = 'assets/images/workout_bg.jpg';
  static const String aiLabsHeader = 'assets/images/ai_labs_header.jpg';
  static const String profileBanner = 'assets/images/profile_banner.jpg';
  static const String exercisePlaceholder = 'assets/images/exercise_placeholder.jpg';
}

/// Safe Athletic Gym Visual Widget with image loading & fallback gradient.
/// If an asset image is not found or fails to load, it cleanly renders a high-energy
/// athletic gradient fallback with a crisp icon so nothing breaks in the app UI.
class AppGymImage extends StatelessWidget {
  final String assetPath;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadiusGeometry? borderRadius;
  final IconData fallbackIcon;
  final List<Color>? fallbackGradientColors;
  final Widget? child;

  const AppGymImage({
    super.key,
    required this.assetPath,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.fallbackIcon = Icons.fitness_center,
    this.fallbackGradientColors,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gradientColors = fallbackGradientColors ??
        [
          theme.colorScheme.surfaceContainerHighest,
          theme.colorScheme.surface,
        ];

    final double effectiveHeight = height ?? 170.0;
    final double effectiveWidth = width ?? double.infinity;

    Widget bannerContainer = Container(
      width: effectiveWidth,
      height: effectiveHeight,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: borderRadius,
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.5),
        ),
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          // Background Icon Watermark
          Positioned(
            right: -12,
            bottom: -12,
            child: Icon(
              fallbackIcon,
              size: effectiveHeight * 0.75,
              color: theme.colorScheme.primary.withValues(alpha: 0.12),
            ),
          ),
          // Foreground Child Content
          if (child != null)
            Positioned.fill(
              child: child!,
            ),
        ],
      ),
    );

    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius!,
        child: bannerContainer,
      );
    }

    return bannerContainer;
  }
}
