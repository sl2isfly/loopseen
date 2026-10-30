import 'package:flutter/material.dart';

/// taste-skill 시트 "Editorial greeting" (seed 80207144) 토큰. 색은 데이터에만, 크롬은 무채색.
/// 다크는 시트에 없어서 skill 기본 다크 토큰(app-screens §9.3·§9.5): 무채색 검정 계열, 밝기 단계로 면 구분,
/// 주 행동은 흰 바탕 검정 글자, 액센트는 4.5:1이 되게 밝힘.
/// [dark]는 MaterialApp.builder에서 시스템 테마를 따라 정함.
class T {
  static bool dark = false;
  static Color _c(int light, int dark_) => Color(dark ? dark_ : light);

  static Color get ground => _c(0xFFFFFFFF, 0xFF111111);
  static Color get surface => _c(0xFFF9F9F9, 0xFF1C1C1C); // 패널 (한 단계 off-white / 한 단계 밝게)
  static Color get raised => _c(0xFFFFFFFF, 0xFF242424); // 패널 안 행 카드
  static Color get border => _c(0xFFEAEAEA, 0xFF2E2E2E);
  static Color get rule => _c(0xFFF3F3F3, 0xFF1F1F1F);
  static Color get control => _c(0xFFD9D9D6, 0xFF444444);
  static Color get text => _c(0xFF1F201D, 0xFFFFFFFF);
  static Color get muted => _c(0xFF636361, 0xFFB4B4B4);
  static Color get accent => _c(0xFF1B6E66, 0xFF3FA99C); // 데이터(멈춘 자리)에만
  static Color get negative => _c(0xFFB42318, 0xFFE5566F);
  static Color get primary => _c(0xFF1F201D, 0xFFFFFFFF); // 주 행동
  static Color get onPrimary => _c(0xFFFFFFFF, 0xFF111111);
  static Color get secondary => _c(0xFFEDEDEB, 0xFF2A2A2A); // 보조 행동 회색 알약
  static Color get chipInk => _c(0xFF3D3D3A, 0xFFD0D0D0);
  static Color get noticeBg => _c(0xFFFFFBEB, 0xFF2A2210);
  static Color get noticeBorder => _c(0xFFFDE68A, 0xFF6B5418);
  static Color get noticeInk => _c(0xFF92400E, 0xFFF2C46D);

  static const radiusPanel = 22.0;
  static const radiusRow = 14.0;
  static const gap = 16.0;
  static const pad = 16.0; // 폰 여백·패널 안쪽
  static const rowHeight = 63.0;
  static const controlHeight = 44.0; // 폰 터치 최소

  static const tabular = [FontFeature.tabularFigures()];

  static TextStyle get greeting =>
      TextStyle(fontSize: 26, height: 1.3, fontWeight: FontWeight.w400, color: text, letterSpacing: -0.3);
  static TextStyle get title =>
      TextStyle(fontSize: 22, height: 1.3, fontWeight: FontWeight.w400, color: text, letterSpacing: -0.2);
  static TextStyle get section => TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w600, color: text);
  static TextStyle get lead => TextStyle(fontSize: 17, height: 1.35, fontWeight: FontWeight.w500, color: text);
  static TextStyle get body => TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w500, color: text);
  static TextStyle get meta => TextStyle(fontSize: 12.5, height: 1.4, color: muted);
  static TextStyle get kpi =>
      TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w400, color: text, fontFeatures: tabular);

  static ThemeData theme(bool isDark) {
    final was = dark;
    dark = isDark;
    final base = ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF1B6E66),
      brightness: isDark ? Brightness.dark : Brightness.light,
    );
    final t = base.copyWith(
      scaffoldBackgroundColor: ground,
      appBarTheme: AppBarTheme(
        backgroundColor: ground,
        surfaceTintColor: Colors.transparent,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 52,
        titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: text),
      ),
      dividerColor: rule,
      iconTheme: IconThemeData(color: muted, size: 22),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: primary,
        contentTextStyle: TextStyle(color: onPrimary),
        actionTextColor: onPrimary,
      ),
    );
    dark = was;
    return t;
  }
}
