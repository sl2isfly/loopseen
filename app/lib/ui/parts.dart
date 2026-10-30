import 'package:flutter/material.dart';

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
  const Panel({super.key, required this.title, this.count, this.trailing, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: T.surface, borderRadius: BorderRadius.circular(T.radiusPanel)),
      padding: const EdgeInsets.fromLTRB(T.pad, 14, T.pad, T.pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 32,
            child: Row(children: [
              Text(title, style: T.section),
              if (count != null) ...[const SizedBox(width: 8), Chip0(count!)],
              const Spacer(),
              ?trailing,
            ]),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

/// 숫자 칩 (회색 알약)
class Chip0 extends StatelessWidget {
  final String text;
  const Chip0(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: T.raised, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: const TextStyle(fontSize: 12, color: T.chipInk, fontFeatures: T.tabular)),
      );
}

/// 패널 안 행 카드: 패널보다 한 단계 밝고 테두리 한 단계 진함
class RowCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  const RowCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.fromLTRB(14, 10, 6, 10)});
  @override
  Widget build(BuildContext context) => Material(
        color: T.raised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(T.radiusRow),
          side: const BorderSide(color: T.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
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
          foregroundColor: Colors.white,
          minimumSize: const Size(0, T.controlHeight),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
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
          minimumSize: const Size(0, T.controlHeight),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
        child: Text(label),
      );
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
          const Spacer(),
          Text('$seen일 봄', style: T.meta.copyWith(color: T.text, fontFeatures: T.tabular)),
        ]),
        const SizedBox(height: 6),
        SizedBox(
          height: cell,
          child: Row(children: [
            for (var i = days - 1; i >= 0; i--) ...[
              Expanded(child: _Day(on: s.days.contains(today.subtract(Duration(days: i))), today: i == 0)),
              if (i > 0) const SizedBox(width: 4),
            ],
          ]),
        ),
        if (p != null) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 6,
              child: Stack(fit: StackFit.expand, children: [
                const ColoredBox(color: T.border),
                FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: p, child: const ColoredBox(color: T.accent)),
              ]),
            ),
          ),
          const SizedBox(height: 6),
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
