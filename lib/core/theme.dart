import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// ألوان المتجر (نفس ألوان topadstore.com): كحلي الهيدر + برتقالي/ذهبي الأزرار
class Brand {
  static const navy = Color(0xFF131921); // هيدر المتجر
  static const navy2 = Color(0xFF232F3E); // شريط التنقل
  static const slate = Color(0xFF37475A);
  static const orange = Color(0xFFFF9900);
  static const gold = Color(0xFFFEBD69);
  static const yellow = Color(0xFFFFD814); // زر «أضف للسلة»
  static const link = Color(0xFF007185);
  static const teal = Color(0xFF008296); // لون التبويب المختار في تطبيق أمازون
  static const sun = Color(0xFFFFA41C); // زر «اشترِ الآن»
  static const page = Color(0xFFEAEDED);

  static const green = Color(0xFF067D62);
  static const red = Color(0xFFB12704);
  static const amber = Color(0xFFB25E00);
  static const blue = Color(0xFF0B5CAD);
  static const purple = Color(0xFF6B4FBB);

  /// تدرّج الهيدر مثل تطبيق أمازون (فيروزي ← نعناعي) والنص عليه كحلي
  static const header = LinearGradient(colors: [Color(0xFF7FD4E0), Color(0xFF9EE3D6), Color(0xFFB7EBCB)], begin: AlignmentDirectional.topStart, end: AlignmentDirectional.bottomEnd);

  /// تدرّج الأزرار الصفراء
  static const accent = LinearGradient(colors: [Color(0xFFFFE15A), yellow], begin: Alignment.topCenter, end: Alignment.bottomCenter);
}

/// الخطوط المتاحة داخل التطبيق (من الإعدادات ← المظهر)
class AppFont {
  const AppFont(this.id, this.family, this.label);

  final String id;
  final String? family; // null = خط الآيفون
  final String label;

  static const all = [
    AppFont('cairo', 'Cairo', 'Cairo'),
    AppFont('plex', 'IBMPlexSansArabic', 'IBM Plex Sans Arabic'),
    AppFont('almarai', 'Almarai', 'Almarai'),
    AppFont('system', null, 'San Francisco (iOS)'),
  ];

  static const defaultId = 'cairo';

  static AppFont of(String? id) => all.firstWhere((f) => f.id == id, orElse: () => all.first);
}

class AppTheme {
  static const _radius = 20.0;

  static ThemeData build(Brightness b, {String? font}) {
    final dark = b == Brightness.dark;
    final family = AppFont.of(font).family;
    final bg = dark ? const Color(0xFF0B0F14) : const Color(0xFFF3F4F4);
    final card = dark ? const Color(0xFF161D26) : Colors.white;
    final line = dark ? const Color(0xFF2B3644) : const Color(0xFFE3E6E6);
    final fg = dark ? const Color(0xFFEEF1F4) : Brand.navy;
    final muted = dark ? const Color(0xFF9AA5B1) : const Color(0xFF565959);

    final scheme = ColorScheme.fromSeed(seedColor: Brand.yellow, brightness: b).copyWith(
      primary: dark ? Brand.yellow : Brand.navy2,
      onPrimary: dark ? Brand.navy : Colors.white,
      primaryContainer: dark ? const Color(0xFF3A2A12) : const Color(0xFFFFF1DB),
      onPrimaryContainer: dark ? Brand.gold : Brand.amber,
      secondary: Brand.yellow,
      onSecondary: Brand.navy,
      secondaryContainer: dark ? const Color(0xFF3A2A12) : const Color(0xFFFFE8C2),
      onSecondaryContainer: dark ? Brand.gold : Brand.navy,
      tertiary: Brand.teal,
      surface: card,
      onSurface: fg,
      surfaceContainerLowest: card,
      surfaceContainerLow: dark ? const Color(0xFF131A22) : const Color(0xFFF7F8F8),
      surfaceContainer: dark ? const Color(0xFF1B2430) : const Color(0xFFF3F4F4),
      surfaceContainerHigh: dark ? const Color(0xFF1F2935) : const Color(0xFFEDEFEF),
      surfaceContainerHighest: dark ? const Color(0xFF243040) : const Color(0xFFE6E9E9),
      outline: muted,
      outlineVariant: line,
      error: dark ? const Color(0xFFFF8F7A) : Brand.red,
    );

    final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: family, brightness: b);
    final text = base.textTheme.apply(bodyColor: fg, displayColor: fg, fontFamily: family);

    return base.copyWith(
      scaffoldBackgroundColor: bg,
      textTheme: text.copyWith(
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.2),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        bodyMedium: text.bodyMedium?.copyWith(height: 1.45),
      ),
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        backgroundColor: bg.withValues(alpha: .94),
        foregroundColor: fg,
        systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(fontFamily: family, fontSize: 17.5, fontWeight: FontWeight.w800, color: fg),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: card,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.black.withValues(alpha: dark ? .4 : .06),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_radius),
          side: BorderSide(color: line.withValues(alpha: dark ? .7 : .55)),
        ),
      ),
      dividerTheme: DividerThemeData(color: line.withValues(alpha: .7), thickness: .8, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? const Color(0xFF1B2430) : const Color(0xFFF7F8F8),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Brand.teal, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        floatingLabelStyle: TextStyle(color: dark ? Brand.gold : Brand.amber, fontWeight: FontWeight.w600),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: Brand.yellow,
          foregroundColor: Brand.navy,
          disabledBackgroundColor: line,
          minimumSize: const Size(48, 52),
          textStyle: TextStyle(fontFamily: family, fontWeight: FontWeight.w800, fontSize: 15.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: fg,
          minimumSize: const Size(48, 48),
          side: BorderSide(color: line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: dark ? Brand.gold : Brand.link)),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: Brand.yellow,
        foregroundColor: Brand.navy,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 66,
        elevation: 0,
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Brand.yellow.withValues(alpha: dark ? .22 : .35),
        indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? (dark ? Brand.orange : Brand.navy2) : muted, size: 24)),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(fontFamily: family, fontSize: 11.5, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500, color: s.contains(WidgetState.selected) ? fg : muted),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Brand.teal : null),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.transparent : null),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Brand.yellow.withValues(alpha: .45) : null),
          foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? (dark ? Brand.gold : Brand.navy) : muted),
          side: WidgetStatePropertyAll(BorderSide(color: line)),
          textStyle: WidgetStatePropertyAll(TextStyle(fontFamily: family, fontWeight: FontWeight.w700)),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: line),
        selectedColor: Brand.yellow.withValues(alpha: .45),
        labelStyle: TextStyle(fontFamily: family, fontWeight: FontWeight.w600, color: fg),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: Brand.teal, linearTrackColor: line, circularTrackColor: Colors.transparent),
      badgeTheme: const BadgeThemeData(backgroundColor: Brand.sun, textColor: Brand.navy),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        iconColor: dark ? Brand.gold : Brand.navy2,
        titleTextStyle: TextStyle(fontFamily: family, fontSize: 15, fontWeight: FontWeight.w600, color: fg),
        subtitleTextStyle: TextStyle(fontFamily: family, fontSize: 12.5, color: muted),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: Brand.navy2,
        contentTextStyle: TextStyle(fontFamily: family, color: Colors.white, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
