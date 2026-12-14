import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/native_bridge.dart';

import '../data/supported_apps.dart';
import '../logic/unfinished.dart';
import 'format.dart';
import 'tokens.dart';

/// 룹시 표시: 끊긴 고리 (한 번 돌다 멈춘 자리). 이름 'Loop'에서.
class LoopMark extends StatelessWidget {
  final double size;
  const LoopMark({super.key, this.size = 22});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _MarkPainter());
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width * 0.16;
    final r = Rect.fromLTWH(w / 2, w / 2, s.width - w, s.height - w);
    final p = Paint()
      ..color = T.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    c.drawArc(r, -1.2, 5.2, false, p); // 거의 한 바퀴, 끝이 열려 있음
    final dot = Paint()..color = T.accent;
    final a = -1.2 + 5.2; // 멈춘 자리
    final center = r.center;
    c.drawCircle(center + Offset.fromDirection(a, r.width / 2), w * 0.9, dot);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 패널: 한 단계 off-white, 큰 라운드, 테두리·그림자 없음
class Panel extends StatelessWidget {
  final String title;
  final String? count;
  final Widget? trailing;
  final List<Widget> children;

  /// 접고 펼 수 있는 구역이면 지금 펼쳐졌는지. null이면 늘 펼쳐 둠.
  final bool? open;
  final VoidCallback? onToggle;
  const Panel({super.key, required this.title, this.count, this.trailing, required this.children, this.open, this.onToggle});

  @override
  Widget build(BuildContext context) {
    final head = SizedBox(
      height: 32,
      child: Row(children: [
        Text(title, style: T.section),
        if (count != null) ...[SizedBox(width: 8), Chip0(count!)],
        Spacer(),
        ?trailing,
        if (open != null) Icon(open! ? Icons.expand_less : Icons.expand_more, size: 24, color: T.muted),
      ]),
    );
    return Container(
      decoration: BoxDecoration(color: T.surface, borderRadius: BorderRadius.circular(T.radiusPanel)),
      padding: EdgeInsets.fromLTRB(T.pad, 14, T.pad, T.pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (open == null)
            head
          else
            Semantics(
              button: true,
              label: open! ? '$title 접기' : '$title 펼치기',
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onToggle, child: head),
            ),
          if (open ?? true) ...[SizedBox(height: 10), ...children],
        ],
      ),
    );
  }
}

/// 수집이 꺼졌을 때의 알림 줄 (홈·기록 공통). 꺼지면 아무것도 안 모임 (10-29에 이틀 동안 모르고 지나감)
class OffNotice extends StatelessWidget {
  final VoidCallback onTurnOn;
  const OffNotice({super.key, required this.onTurnOn});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: T.noticeBg,
          border: Border.all(color: T.noticeBorder),
          borderRadius: BorderRadius.circular(T.radiusRow),
        ),
        padding: EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(children: [
          Expanded(
            child: Text('수집이 꺼져 있어요. 지금은 아무것도 기록되지 않아요.',
                style: TextStyle(fontSize: 13, color: T.noticeInk, height: 1.4)),
          ),
          TextButton(
            onPressed: onTurnOn,
            style: TextButton.styleFrom(foregroundColor: T.noticeInk, minimumSize: Size(0, 44)),
            child: Text('켜기', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      );
}

/// 구역: 제목 줄 + 내용. 회색 패널 없이 바탕 위에 바로 (홈은 카드 안에 카드가 겹쳐 보여서 한 겹으로, 11-30)
class Section extends StatelessWidget {
  final String title;
  final String? count;
  final Widget? trailing;
  final List<Widget> children;
  const Section({super.key, required this.title, this.count, this.trailing, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 44,
          child: Row(children: [
            Text(title, style: T.section.copyWith(fontSize: 19, letterSpacing: -0.6)),
            if (count != null) ...[SizedBox(width: 7), Text(count!, style: T.meta.copyWith(fontSize: 14, fontFeatures: T.tabular))],
            Spacer(),
            ?trailing,
          ]),
        ),
        SizedBox(height: 4),
        ...children,
      ],
    );
  }
}

/// 숫자 칩 (회색 알약)
class Chip0 extends StatelessWidget {
  final String text;
  const Chip0(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: T.raised, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: TextStyle(fontSize: 12, color: T.chipInk, fontFeatures: T.tabular)),
      );
}

/// 패널 안 행 카드: 패널보다 한 단계 밝고 테두리 한 단계 진함
class RowCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsets padding;
  const RowCard(
      {super.key, required this.child, this.onTap, this.onLongPress, this.padding = const EdgeInsets.fromLTRB(14, 10, 6, 10)});
  @override
  Widget build(BuildContext context) => Material(
        color: T.raised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(T.radiusRow),
          side: BorderSide(color: T.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, onLongPress: onLongPress, child: Padding(padding: padding, child: child)),
      );
}

/// 주 행동: 거의 검정 알약
class PrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onPressed;
  const PrimaryButton(this.label, {super.key, this.icon, required this.onPressed});
  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: onPressed,
        icon: icon == null ? null : Icon(icon, size: 18),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: T.primary,
          foregroundColor: T.onPrimary,
          minimumSize: Size(0, 48),
          padding: EdgeInsets.symmetric(horizontal: 20),
          shape: StadiumBorder(),
          textStyle: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.2),
        ),
      );
}

/// 보조 행동: 회색 알약
class SecondaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  const SecondaryButton(this.label, {super.key, required this.onPressed});
  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: T.secondary,
          foregroundColor: T.text,
          minimumSize: Size(0, T.controlHeight),
          padding: EdgeInsets.symmetric(horizontal: 16),
          shape: StadiumBorder(),
          textStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        child: Text(label),
      );
}

/// 테두리만 있는 알약 (내일 다시·치우기처럼 주 행동 옆의 조용한 선택)
class GhostButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  const GhostButton(this.label, {super.key, required this.onPressed});
  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: T.muted,
          side: BorderSide(color: T.border),
          minimumSize: Size(0, T.controlHeight),
          padding: EdgeInsets.symmetric(horizontal: 16),
          shape: StadiumBorder(),
          textStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        child: Text(label),
      );
}

/// 줄 끝의 작은 알약 ("열기", "4분 남음"). 누르는 자리는 44 높이, 보이는 알약은 작게
class Pill extends StatelessWidget {
  final String label;
  final bool accent;
  final VoidCallback? onTap;
  const Pill(this.label, {super.key, this.accent = false, this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        customBorder: StadiumBorder(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: T.controlHeight, minWidth: T.controlHeight),
          child: Center(
            widthFactor: 1,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: accent ? T.accentTint : T.secondary, borderRadius: BorderRadius.circular(999)),
              child: Text(label,
                  style: TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600, color: accent ? T.accent : T.muted, fontFeatures: T.tabular)),
            ),
          ),
        ),
      );
}

/// 흰 카드 + 옅은 그림자 (홈 첫 카드, 할 일 상자). 다크에선 그림자 대신 가는 테두리
class SoftCard extends StatelessWidget {
  final Widget child;
  final double radius;
  const SoftCard({super.key, required this.child, this.radius = 24});
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius), boxShadow: T.shadow),
        child: Material(
          color: T.raised,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
            side: BorderSide(color: T.dark ? T.border : Color(0x0D3C321E)),
          ),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      );
}

/// 폰에 깔린 앱 아이콘을 한 번 읽어 두는 곳. 아직 못 읽었거나 없는 앱이면 null
class AppIcons {
  static final _cache = <String, Uint8List?>{};
  static final _asked = <String>{};
  static final tick = ValueNotifier<int>(0); // 새 아이콘이 들어오면 다시 그리게

  static Uint8List? of(String pkg) {
    if (_asked.add(pkg)) {
      NativeBridge.appIcon(pkg).then((b) {
        _cache[pkg] = b;
        if (b != null) tick.value++;
      });
    }
    return _cache[pkg];
  }
}

/// 어느 앱에서 본 것인지: 그 앱의 진짜 아이콘. 못 읽으면(앱이 지워짐 등) 옅은 색 칸 + 종류 그림(영상·웹·사진·대화)
class AppBadge extends StatelessWidget {
  final String pkg;
  final double size;
  final bool round;
  const AppBadge(this.pkg, {super.key, this.size = 46, this.round = false});

  static (IconData, int, int, int, int) _of(String pkg) => switch (pkg) {
        'com.google.android.youtube' => (Icons.play_arrow_rounded, 0xFFFBE4E1, 0xFFD9362B, 0xFF3A211F, 0xFFFF8A7E),
        'com.android.chrome' => (Icons.public, 0xFFE4ECF7, 0xFF2C5BA8, 0xFF1E2A3C, 0xFF8DB4EE),
        'com.nhn.android.search' => (Icons.article_outlined, 0xFFE3EFE6, 0xFF2F7A52, 0xFF1E3027, 0xFF7CC79C),
        'com.instagram.android' => (Icons.photo_camera_outlined, 0xFFEFE6F3, 0xFF7A4A94, 0xFF2E2434, 0xFFC29ADB),
        'com.kakao.talk' => (Icons.chat_bubble_outline, 0xFFF7EBCB, 0xFF8A6410, 0xFF33290F, 0xFFE6C36A),
        _ => (Icons.apps, 0xFFEFEAE2, 0xFF6F6A60, 0xFF2A2723, 0xFFA8A297),
      };

  static IconData icon(String pkg) => _of(pkg).$1;

  static Color ink(String pkg) {
    final v = _of(pkg);
    return Color(T.dark ? v.$5 : v.$3);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: AppIcons.tick,
        builder: (context, _, _) {
          final bytes = AppIcons.of(pkg);
          if (bytes == null) return _fallback();
          return Semantics(
            label: appName(pkg),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(round ? size : size * 0.3),
              child: Image.memory(bytes,
                  width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium),
            ),
          );
        },
      );

  Widget _fallback() {
    final v = _of(pkg);
    return Semantics(
      label: appName(pkg),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Color(T.dark ? v.$4 : v.$2),
          borderRadius: BorderRadius.circular(round ? size : size * 0.33),
        ),
        child: Icon(v.$1, size: size * 0.52, color: Color(T.dark ? v.$5 : v.$3)),
      ),
    );
  }
}

/// 시그니처 '멈춘 자리': 최근 [days]일 중 본 날(액센트 칸) + 영상이면 멈춘 비율. 색은 여기에만.
class StopStrip extends StatelessWidget {
  final TaskSignals s;
  final DateTime now;
  final int days;
  final double cell;
  final String? progressText; // "11분 5초 중 8분 55초"
  const StopStrip({super.key, required this.s, required this.now, this.days = 14, this.cell = 12, this.progressText});

  @override
  Widget build(BuildContext context) {
    final today = dayOf(now);
    final seen = s.days.where((d) => today.difference(d).inDays < days).length;
    final p = s.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 라벨은 칸 위 한 줄 (옆에 두면 폰 폭에서 세 줄로 접힘)
        Row(children: [
          Text('최근 $days일', style: T.meta),
          Spacer(),
          Text('$seen일 봄', style: T.meta.copyWith(color: T.text, fontFeatures: T.tabular)),
        ]),
        SizedBox(height: 6),
        SizedBox(
          height: cell,
          child: Row(children: [
            for (var i = days - 1; i >= 0; i--) ...[
              Expanded(child: _Day(on: s.days.contains(today.subtract(Duration(days: i))), today: i == 0)),
              if (i > 0) SizedBox(width: 4),
            ],
          ]),
        ),
        if (p != null) ...[
          SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 6,
              child: Stack(fit: StackFit.expand, children: [
                ColoredBox(color: T.border),
                FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: p, child: ColoredBox(color: T.accent)),
              ]),
            ),
          ),
          SizedBox(height: 6),
          Text(progressText == null ? '${(p * 100).round()}%에서 멈춤' : '$progressText에서 멈춤',
              style: T.meta.copyWith(fontFeatures: T.tabular)),
        ],
      ],
    );
  }
}

class _Day extends StatelessWidget {
  final bool on;
  final bool today;
  const _Day({required this.on, required this.today});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: on ? T.accent : T.border,
          borderRadius: BorderRadius.circular(3),
          border: today ? Border.all(color: T.text, width: 1.5) : null,
        ),
      );
}
