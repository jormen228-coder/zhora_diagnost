import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Единая семантическая палитра «Жоры Диагноста» для тёмной (гаражной) и светлой (дневной) тем.
class AppPalette {
  const AppPalette({
    required this.isDark,
    required this.bg,
    required this.barBg,
    required this.statusBarBg,
    required this.card,
    required this.cardBorder,
    required this.codeBg,
    required this.textPrimary,
    required this.textMuted,
    required this.textFaint,
    required this.accent,
    required this.ok,
    required this.warning,
    required this.danger,
    required this.gridLine,
    required this.moneySavedText,
    required this.carBodyTop,
    required this.carBodyBottom,
    required this.carWheel,
    required this.carGlass,
    required this.nodeBg,
  });

  final bool isDark;
  final Color bg;
  final Color barBg;
  final Color statusBarBg;
  final Color card;
  final Color cardBorder;
  final Color codeBg;
  final Color textPrimary;
  final Color textMuted;
  final Color textFaint;
  final Color accent;
  final Color ok;
  final Color warning;
  final Color danger;
  final Color gridLine;
  final Color moneySavedText;
  final Color carBodyTop;
  final Color carBodyBottom;
  final Color carWheel;
  final Color carGlass;
  final Color nodeBg;

  static const AppPalette dark = AppPalette(
    isDark: true,
    bg: Color(0xFF0E131B),
    barBg: Color(0xFF121822),
    statusBarBg: Color(0xFF111824),
    card: Color(0xFF161D29),
    cardBorder: Color(0xFF263244),
    codeBg: Color(0xFF0B1017),
    textPrimary: Color(0xFFF8FAFC),
    textMuted: Color(0xFFB6C2D2),
    textFaint: Color(0xFF8191A6),
    accent: Color(0xFF38BDF8),
    ok: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
    gridLine: Color(0x1FFFFFFF),
    moneySavedText: Color(0xFFBBF7D0),
    carBodyTop: Color(0xFF1A2639),
    carBodyBottom: Color(0xFF121A28),
    carWheel: Color(0xFF283548),
    carGlass: Color(0xB80B121D),
    nodeBg: Color(0xEB0E141F),
  );

  static const AppPalette light = AppPalette(
    isDark: false,
    bg: Color(0xFFF1F5F9),
    barBg: Color(0xFFFFFFFF),
    statusBarBg: Color(0xFFE2E8F0),
    card: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFCBD5E1),
    codeBg: Color(0xFFE2E8F0),
    textPrimary: Color(0xFF0F172A),
    textMuted: Color(0xFF475569),
    textFaint: Color(0xFF64748B),
    accent: Color(0xFF0284C7),
    ok: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    danger: Color(0xFFDC2626),
    gridLine: Color(0x220F172A),
    moneySavedText: Color(0xFF166534),
    carBodyTop: Color(0xFFE2E8F0),
    carBodyBottom: Color(0xFFCBD5E1),
    carWheel: Color(0xFF475569),
    carGlass: Color(0xAA64748B),
    nodeBg: Color(0xF5FFFFFF),
  );

  static AppPalette of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}

/// Темы оформления и сохранение выбора пользователя в SharedPreferences.
class AppThemeConfig {
  static const String _prefKey = 'zhora_theme_mode_v3';

  static Future<ThemeMode> loadSavedMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getString(_prefKey);
      if (val == 'light') return ThemeMode.light;
      return ThemeMode.dark;
    } catch (_) {
      return ThemeMode.dark;
    }
  }

  static Future<void> saveMode(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, mode == ThemeMode.light ? 'light' : 'dark');
    } catch (_) {}
  }

  static ThemeData buildDarkTheme() {
    const p = AppPalette.dark;
    final cs = ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: Brightness.dark,
      surface: p.card,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: cs,
      scaffoldBackgroundColor: p.bg,
      cardTheme: CardThemeData(
        color: p.card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: p.cardBorder),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.barBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.barBg,
        indicatorColor: p.accent.withValues(alpha: 0.18),
      ),
    );
  }

  static ThemeData buildLightTheme() {
    const p = AppPalette.light;
    final cs = ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: Brightness.light,
      surface: p.card,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: cs,
      scaffoldBackgroundColor: p.bg,
      cardTheme: CardThemeData(
        color: p.card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: p.cardBorder),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.barBg,
        foregroundColor: p.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.barBg,
        indicatorColor: p.accent.withValues(alpha: 0.16),
      ),
    );
  }
}
