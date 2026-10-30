import 'package:flutter/material.dart';

/// taste-skill 시트 "Editorial greeting" (seed 80207144) 토큰. 색은 데이터에만, 크롬은 무채색.
class T {
  static const ground = Color(0xFFFFFFFF);
  static const surface = Color(0xFFF9F9F9); // 패널 (한 단계 off-white)
  static const raised = Color(0xFFFFFFFF); // 패널 안 행 카드
  static const border = Color(0xFFEAEAEA);
  static const rule = Color(0xFFF3F3F3);
  static const control = Color(0xFFD9D9D6);
  static const text = Color(0xFF1F201D);
  static const muted = Color(0xFF636361);
  static const accent = Color(0xFF1B6E66); // 데이터(멈춘 자리)에만, 화면의 2% 미만
  static const negative = Color(0xFFB42318);
  static const primary = Color(0xFF1F201D); // 주 행동은 거의 검정
  static const secondary = Color(0xFFEDEDEB); // 보조 행동 회색 알약
  static const chipBg = Color(0xFFF3F3F3);
  static const chipInk = Color(0xFF3D3D3A);
  static const noticeBg = Color(0xFFFFFBEB);
  static const noticeBorder = Color(0xFFFDE68A);
  static const noticeInk = Color(0xFF92400E);

  static const radiusPanel = 22.0;
  static const radiusRow = 14.0;
  static const gap = 16.0;
  static const pad = 16.0; // 폰 여백·패널 안쪽
  static const rowHeight = 63.0;
  static const controlHeight = 44.0; // 폰 터치 최소

  static const tabular = [FontFeature.tabularFigures()];

  static const greeting = TextStyle(fontSize: 26, height: 1.3, fontWeight: FontWeight.w400, color: text, letterSpacing: -0.3);
  static const title = TextStyle(fontSize: 22, height: 1.3, fontWeight: FontWeight.w400, color: text, letterSpacing: -0.2);
  static const section = TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w600, color: text);
  static const lead = TextStyle(fontSize: 17, height: 1.35, fontWeight: FontWeight.w500, color: text);
  static const body = TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w500, color: text);
  static const meta = TextStyle(fontSize: 12.5, height: 1.4, color: muted);
  static const kpi = TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w400, color: text, fontFeatures: tabular);

  static ThemeData theme() {
    final base = ThemeData(useMaterial3: true, colorSchemeSeed: accent, brightness: Brightness.light);
    return base.copyWith(
      scaffoldBackgroundColor: ground,
      appBarTheme: const AppBarTheme(
        backgroundColor: ground,
        surfaceTintColor: Colors.transparent,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 52,
        titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: text),
      ),
      dividerColor: rule,
      iconTheme: const IconThemeData(color: muted, size: 22),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: primary),
    );
  }
}
