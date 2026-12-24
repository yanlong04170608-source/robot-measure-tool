import 'package:flutter/material.dart';

/// 工业级双主题自定义色彩扩展（管廊暗光高对比 / 户外强光高反差）
class AppPalette extends ThemeExtension<AppPalette> {
  final Color bg;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color textPrimary;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color amber;
  final Color passBg;
  final Color passText;
  final Color passBorder;
  final Color failBg;
  final Color failText;
  final Color failBorder;

  const AppPalette({
    required this.bg,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.textPrimary,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.amber,
    required this.passBg,
    required this.passText,
    required this.passBorder,
    required this.failBg,
    required this.failText,
    required this.failBorder,
  });

  /// 地下管廊暗光主题（默认）：深炭黑护眼底色 + 荧光青高亮仪表
  static const AppPalette dark = AppPalette(
    bg: Color(0xFF0B1017),
    surface: Color(0xFF131C28),
    surfaceElevated: Color(0xFF1B2738),
    border: Color(0xFF26354A),
    textPrimary: Color(0xFFF1F5F9),
    textMuted: Color(0xFF94A3B8),
    accent: Color(0xFF22D3EE),
    accentSoft: Color(0x2422D3EE),
    amber: Color(0xFFFBBF24),
    passBg: Color(0x2E10B981),
    passText: Color(0xFF34D399),
    passBorder: Color(0x7334D399),
    failBg: Color(0x33EF4444),
    failText: Color(0xFFF87171),
    failBorder: Color(0x80F87171),
  );

  /// 户外阳光强光主题：纯白高反差底色 + 深海军蓝/工程青仪表
  static const AppPalette light = AppPalette(
    bg: Color(0xFFF4F7FB),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFE7EEF6),
    border: Color(0xFFCBD5E1),
    textPrimary: Color(0xFF0F172A),
    textMuted: Color(0xFF475569),
    accent: Color(0xFF0284C7),
    accentSoft: Color(0x1F0284C7),
    amber: Color(0xFFB45309),
    passBg: Color(0x2910B981),
    passText: Color(0xFF047857),
    passBorder: Color(0x66047857),
    failBg: Color(0x24DC2626),
    failText: Color(0xFFB91C1C),
    failBorder: Color(0x73B91C1C),
  );

  @override
  AppPalette copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceElevated,
    Color? border,
    Color? textPrimary,
    Color? textMuted,
    Color? accent,
    Color? accentSoft,
    Color? amber,
    Color? passBg,
    Color? passText,
    Color? passBorder,
    Color? failBg,
    Color? failText,
    Color? failBorder,
  }) {
    return AppPalette(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      amber: amber ?? this.amber,
      passBg: passBg ?? this.passBg,
      passText: passText ?? this.passText,
      passBorder: passBorder ?? this.passBorder,
      failBg: failBg ?? this.failBg,
      failText: failText ?? this.failText,
      failBorder: failBorder ?? this.failBorder,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      bg: Color.lerp(bg, other.bg, t) ?? bg,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t) ?? surfaceElevated,
      border: Color.lerp(border, other.border, t) ?? border,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t) ?? accentSoft,
      amber: Color.lerp(amber, other.amber, t) ?? amber,
      passBg: Color.lerp(passBg, other.passBg, t) ?? passBg,
      passText: Color.lerp(passText, other.passText, t) ?? passText,
      passBorder: Color.lerp(passBorder, other.passBorder, t) ?? passBorder,
      failBg: Color.lerp(failBg, other.failBg, t) ?? failBg,
      failText: Color.lerp(failText, other.failText, t) ?? failText,
      failBorder: Color.lerp(failBorder, other.failBorder, t) ?? failBorder,
    );
  }
}

/// 应用主题工厂
class AppTheme {
  /// 构建深色管廊主题
  static ThemeData buildDarkTheme() {
    const p = AppPalette.dark;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: p.bg,
      colorScheme: ColorScheme.dark(
        primary: p.accent,
        surface: p.surface,
        onSurface: p.textPrimary,
      ),
      extensions: const [p],
    );
  }

  /// 构建浅色户外强光主题
  static ThemeData buildLightTheme() {
    const p = AppPalette.light;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: p.bg,
      colorScheme: ColorScheme.light(
        primary: p.accent,
        surface: p.surface,
        onSurface: p.textPrimary,
      ),
      extensions: const [p],
    );
  }
}

/// 便捷从 BuildContext 获取当前工业色板
extension AppPaletteContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>() ?? AppPalette.dark;
}
