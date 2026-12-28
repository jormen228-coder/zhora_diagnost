import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Спокойная системная палитра в духе Apple (iOS / macOS HIG).
/// Минимум шума, мягкие нейтральные поверхности, деликатные разделители и спокойные акценты.
class AppPalette {
  const AppPalette({
    required this.isDark,
    required this.bg,
    required this.barBg,
    required this.statusBarBg,
    required this.card,
    required this.cardBorder,
    required this.separator,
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
  final Color separator;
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

  /// Светлая спокойная тема Apple (по умолчанию — как Apple Health / Настройки iOS).
  static const AppPalette light = AppPalette(
    isDark: false,
    bg: Color(0xFFF2F2F7), // iOS systemGroupedBackground
    barBg: Color(0xFFF9F9FB),
    statusBarBg: Color(0xFFEBEBF0),
    card: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFE5E5EA),
    separator: Color(0xFFE5E5EA),
    codeBg: Color(0xFFF2F2F7),
    textPrimary: Color(0xFF1D1D1F),
    textMuted: Color(0xFF6E6E73),
    textFaint: Color(0xFF8E8E93),
    accent: Color(0xFF007AFF), // Apple System Blue
    ok: Color(0xFF248A3D), // Apple Accessible Green
    warning: Color(0xFFB25000), // Apple Accessible Orange
    danger: Color(0xFFD70015), // Apple Accessible Red
    gridLine: Color(0x14000000),
    moneySavedText: Color(0xFF1E6F31),
    carBodyTop: Color(0xFFEAEAEF),
    carBodyBottom: Color(0xFFDFDFE6),
    carWheel: Color(0xFF8E8E93),
    carGlass: Color(0x443A3A3C),
    nodeBg: Color(0xFAFFFFFF),
  );

  /// Спокойная графитовая тёмная тема Apple (OLED / macOS Dark — без кислотного неона).
  static const AppPalette dark = AppPalette(
    isDark: true,
    bg: Color(0xFF0B0B0D),
    barBg: Color(0xFF141416),
    statusBarBg: Color(0xFF1C1C1E),
    card: Color(0xFF1C1C1E), // iOS secondarySystemGroupedBackground
    cardBorder: Color(0xFF2C2C2E),
    separator: Color(0xFF2C2C2E),
    codeBg: Color(0xFF2C2C2E),
    textPrimary: Color(0xFFF5F5F7),
    textMuted: Color(0xFF98989D),
    textFaint: Color(0xFF6E6E73),
    accent: Color(0xFF0A84FF), // Apple Dark System Blue
    ok: Color(0xFF30D158), // Apple Dark Green
    warning: Color(0xFFFF9F0A), // Apple Dark Orange
    danger: Color(0xFFFF453A), // Apple Dark Red
    gridLine: Color(0x1AFFFFFF),
    moneySavedText: Color(0xFF86EFAC),
    carBodyTop: Color(0xFF2C2C2E),
    carBodyBottom: Color(0xFF222225),
    carWheel: Color(0xFF48484A),
    carGlass: Color(0x88141416),
    nodeBg: Color(0xF01C1C1E),
  );

  static AppPalette of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}

/// Темы оформления в духе Apple и сохранение выбора пользователя в SharedPreferences.
class AppThemeConfig {
  static const String _prefKey = 'zhora_theme_mode_v4';

  static Future<ThemeMode> loadSavedMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getString(_prefKey);
      if (val == 'dark') return ThemeMode.dark;
      return ThemeMode.light; // Спокойная светлая тема Apple по умолчанию
    } catch (_) {
      return ThemeMode.light;
    }
  }

  static Future<void> saveMode(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, mode == ThemeMode.dark ? 'dark' : 'light');
    } catch (_) {}
  }

  static ThemeData buildLightTheme() {
    const p = AppPalette.light;
    final cs = ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: Brightness.light,
      primary: p.accent,
      surface: p.card,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: cs,
      scaffoldBackgroundColor: p.bg,
      dividerColor: p.separator,
      dividerTheme: DividerThemeData(color: p.separator, thickness: 0.6, space: 0.6),
      cardTheme: CardThemeData(
        color: p.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: p.cardBorder, width: 0.6),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.barBg,
        foregroundColor: p.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.barBg,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.accent.withValues(alpha: 0.12),
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 10.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? p.accent : p.textMuted,
            overflow: TextOverflow.ellipsis,
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.accent,
          side: BorderSide(color: p.cardBorder),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.bg,
        selectedColor: p.accent.withValues(alpha: 0.14),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  static ThemeData buildDarkTheme() {
    const p = AppPalette.dark;
    final cs = ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: Brightness.dark,
      primary: p.accent,
      surface: p.card,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: cs,
      scaffoldBackgroundColor: p.bg,
      dividerColor: p.separator,
      dividerTheme: DividerThemeData(color: p.separator, thickness: 0.6, space: 0.6),
      cardTheme: CardThemeData(
        color: p.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: p.cardBorder, width: 0.6),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.barBg,
        foregroundColor: p.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.barBg,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.accent.withValues(alpha: 0.18),
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 10.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? p.accent : p.textMuted,
            overflow: TextOverflow.ellipsis,
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.accent,
          side: BorderSide(color: p.cardBorder),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.codeBg,
        selectedColor: p.accent.withValues(alpha: 0.22),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}
