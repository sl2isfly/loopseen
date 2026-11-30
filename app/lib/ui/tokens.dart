import 'package:flutter/material.dart';

/// 11-30 "차분하고 고급" 방향 (시안 docs/design/home-v4.html): 따뜻한 흰 바탕, 흰 카드에 옅은 그림자,
/// 굵은 고딕 제목, 검은 알약 버튼. 색은 차분한 갈색 하나(진행 막대·남은 시간)와 진한 아이보리 띠와 앱 표시 칸의 옅은 색.
/// 다크는 따뜻한 검정 계열, 카드는 그림자 대신 한 단계 밝은 면 + 가는 테두리.
/// [dark]는 MaterialApp.builder에서 시스템 테마를 따라 정함.
class T {
  static bool dark = false;
  static Color _c(int light, int dark_) => Color(dark ? dark_ : light);

  static Color get ground => _c(0xFFF6F3EE, 0xFF151412);
  static Color get surface => _c(0xFFEFEAE2, 0xFF1C1A17); // 패널 (바탕보다 한 단계 진하게 / 밝게)
  static Color get raised => _c(0xFFFFFFFF, 0xFF211F1C); // 카드
  static Color get border => _c(0xFFE7E1D6, 0xFF2E2B27);
  static Color get rule => _c(0xFFEFEAE2, 0xFF252220);
  static Color get control => _c(0xFFD6CFC2, 0xFF4A453E);
  static Color get text => _c(0xFF1C1B19, 0xFFF3EFE8);
  static Color get muted => _c(0xFF6F6A60, 0xFFA8A297);
  static Color get faint => _c(0xFF9A9488, 0xFF7C766B); // 인사말 둘째 줄, 안 고른 탭 (본문 글자엔 안 씀)
  static Color get accent => _c(0xFF6B5647, 0xFFC9B39C); // 차분한 갈색 (주황은 튄다는 지적, 11-30)
  static Color get accentTint => _c(0xFFE9E1D3, 0xFF2C2824); // 진한 아이보리: 묶음 띠, 남은 시간 알약
  static Color get accentInk => _c(0xFF2B241F, 0xFFF0E8DC); // 띠 위 큰 글자
  static Color get negative => _c(0xFFB42318, 0xFFE5566F);
  static Color get primary => _c(0xFF1C1B19, 0xFFF3EFE8); // 주 행동
  static Color get onPrimary => _c(0xFFF6F3EE, 0xFF151412);
  static Color get secondary => _c(0xFFEFEAE2, 0xFF2A2723); // 보조 행동 알약
  static Color get chipInk => _c(0xFF4A463F, 0xFFD0CABF);
  static Color get noticeBg => _c(0xFFFFFBEB, 0xFF2A2210);
  static Color get noticeBorder => _c(0xFFFDE68A, 0xFF6B5418);
  static Color get noticeInk => _c(0xFF92400E, 0xFFF2C46D);

  /// 카드 그림자 (다크에선 안 보여서 없음 → 카드가 테두리로 구분)
  static List<BoxShadow> get shadow => dark
      ? const []
      : const [BoxShadow(color: Color(0x173C321E), blurRadius: 34, offset: Offset(0, 14))];

  static const radiusPanel = 22.0;
  static const radiusRow = 18.0;
  static const gap = 16.0;
  static const pad = 20.0; // 폰 여백·패널 안쪽
  static const rowHeight = 63.0;
  static const controlHeight = 44.0; // 폰 터치 최소

  static const tabular = [FontFeature.tabularFigures()];

  static TextStyle get greeting =>
      TextStyle(fontSize: 29, height: 1.28, fontWeight: FontWeight.w700, color: text, letterSpacing: -1.1);
  static TextStyle get title =>
      TextStyle(fontSize: 23, height: 1.3, fontWeight: FontWeight.w700, color: text, letterSpacing: -0.7);
  static TextStyle get section =>
      TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w700, color: text, letterSpacing: -0.3);
  static TextStyle get lead =>
      TextStyle(fontSize: 17, height: 1.38, fontWeight: FontWeight.w600, color: text, letterSpacing: -0.4);
  static TextStyle get body =>
      TextStyle(fontSize: 14.5, height: 1.4, fontWeight: FontWeight.w600, color: text, letterSpacing: -0.2);
  static TextStyle get meta => TextStyle(fontSize: 12.5, height: 1.4, color: muted);
  static TextStyle get kpi =>
      TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w400, color: text, fontFeatures: tabular);

  static ThemeData theme(bool isDark) {
    final was = dark;
    dark = isDark;
    final base = ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF6B5647),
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
        titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: text, letterSpacing: -0.4),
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
