import 'package:flutter/material.dart';

import '../data/supported_apps.dart';
import '../logic/clustering.dart' show ClusterItem;
import '../logic/task_service.dart';
import '../logic/unfinished.dart';
import 'format.dart';
import 'parts.dart';
import 'tokens.dart';

// 홈의 이어보기 조각들. 데이터만 받아 그려서 미리보기(tool/home_preview_test.dart)로 폰 없이 볼 수 있음.

/// 여러 개가 묶였고 이름이 지어진 작업 (설정에서 "AI로 작업 이름 짓기"를 켠 경우)
bool isNamed(TaskGroup t) => t.items.length > 1 && t.name != null;

/// 작성자(채널·계정), 없으면 사이트
String? byOf(ClusterItem i) {
  final a = i.author, d = i.domain;
  if (a != null && a.isNotEmpty) return a;
  return d != null && d.isNotEmpty ? d : null;
}

/// 영상이 아닌 것(문서 등)의 '얼마나 봤는지' 한 줄
String seenLine(Unfinished u) {
  final days = u.signals.days.length, n = u.task.items.length;
  return [
    if (n > 1) '같이 본 것 $n개',
    days > 1 ? '$days일에 걸쳐 다시 봄' : (u.signals.visits > 1 ? '${u.signals.visits}번 들어와 봄' : '한 번 봄'),
  ].join(' · ');
}

/// 인사말: 첫 줄은 진하게, 둘째 줄은 옅게
class Greeting extends StatelessWidget {
  final String first;
  final String? second;
  const Greeting(this.first, {super.key, this.second});
  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text.rich(
          TextSpan(text: first, children: [
            if (second != null) TextSpan(text: '\n$second', style: TextStyle(color: T.faint)),
          ]),
          style: T.greeting,
        ),
      );
}

/// 홈 맨 위 검색칸: 흰 알약 + 옅은 그림자. 누르면 검색 탭
class SearchPill extends StatelessWidget {
  final VoidCallback? onTap;
  const SearchPill({super.key, this.onTap});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '기억 검색',
        child: SoftCard(
          radius: 999,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 54,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Row(children: [
                  Icon(Icons.search, size: 21, color: T.text),
                  SizedBox(width: 11),
                  Expanded(
                    child: Text('어디서 봤더라… 찾아보기',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: T.muted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// 첫 카드. 이름이 지어진 묶음이면 위에 색 띠(묶음 이름 + 어느 앱들인지), 아래에 마지막으로 보던 것.
/// 하나짜리·이름 없는 묶음이면 띠 없이 그 항목만.
class LeadCard extends StatelessWidget {
  final Unfinished u;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback onDetail;
  final VoidCallback onSnooze;
  final VoidCallback onDismiss;
  const LeadCard({
    super.key,
    required this.u,
    required this.now,
    required this.onOpen,
    required this.onDetail,
    required this.onSnooze,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final t = u.task;
    final i = t.latest;
    final p = u.signals.progress;
    final parts = progressParts(i.summary);
    final named = isNamed(t);
    final by = byOf(i);
    final time = friendlyTime(u.signals.last, now);
    return SoftCard(
      child: InkWell(
        onTap: onDetail,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (named) _cover(t),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (named)
                Text('마지막으로 보던 것', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.muted))
              else
                Row(children: [
                  AppBadge(i.pkg, size: 28),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text('${appName(i.pkg)} · $time',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: T.muted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                ]),
              SizedBox(height: named ? 6 : 12),
              Text(i.title,
                  style: T.lead.copyWith(fontSize: 18.5, height: 1.4, letterSpacing: -0.5),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
              SizedBox(height: 6),
              // 제목만으론 뭔지 모를 때가 있어서 누가 올린 것인지(채널·계정), 웹이면 어느 사이트인지도
              Text(
                named
                    ? [appName(i.pkg), ?by, time].join(' · ')
                    : [?by, if (t.items.length > 1) '같이 본 것 ${t.items.length - 1}개'].join(' · '),
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: T.muted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (p != null && parts != null) ...[
                SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    height: 4,
                    child: Stack(fit: StackFit.expand, children: [
                      ColoredBox(color: T.secondary),
                      FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: p, child: ColoredBox(color: T.accent)),
                    ]),
                  ),
                ),
                SizedBox(height: 8),
                Row(children: [
                  Text(parts.at,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: T.text, fontFeatures: T.tabular)),
                  Text('까지 봄', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: T.muted)),
                  Spacer(),
                  Text(parts.total,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: T.muted, fontFeatures: T.tabular)),
                ]),
              ] else ...[
                SizedBox(height: 10),
                Text(seenLine(u), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: T.muted)),
              ],
              SizedBox(height: 16),
              PrimaryButton('이어서 보기', icon: Icons.play_arrow_rounded, onPressed: onOpen),
              SizedBox(height: 8),
              // 시안은 세 버튼이 한 줄인데 폭 360dp 폰(S25)에선 글자가 잘려서 두 줄로
              Row(children: [
                Expanded(child: GhostButton('내일 다시', onPressed: onSnooze)),
                SizedBox(width: 8),
                Expanded(child: GhostButton('치우기', onPressed: onDismiss)),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _cover(TaskGroup t) {
    final pkgs = [...t.apps]..sort();
    return Container(
      color: T.accentTint,
      padding: EdgeInsets.fromLTRB(20, 16, 12, 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('묶음 · 기록 ${t.items.length}개',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: T.accent, fontFeatures: T.tabular)),
            SizedBox(height: 4),
            Text(t.name!,
                style: TextStyle(
                    fontSize: 24, height: 1.25, fontWeight: FontWeight.w700, color: T.accentInk, letterSpacing: -0.9),
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
          ]),
        ),
        SizedBox(width: 8),
        // 어느 앱들에서 본 묶음인지 (겹친 동그라미)
        Row(mainAxisSize: MainAxisSize.min, children: [
          for (final pkg in pkgs.take(3))
            Align(
              widthFactor: 0.74,
              child: Container(
                padding: EdgeInsets.all(2.5),
                decoration: BoxDecoration(color: T.accentTint, shape: BoxShape.circle),
                child: AppBadge(pkg, size: 32, round: true),
              ),
            ),
        ]),
        Icon(Icons.chevron_right, size: 22, color: T.accent),
      ]),
    );
  }
}

/// '더 이어볼 것' 한 줄: 앱 칸, 제목(묶음이면 묶음 이름), 어디서·언제, 끝에 남은 시간 또는 열기
class ResumeRow extends StatelessWidget {
  final Unfinished u;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback onDetail;
  const ResumeRow({super.key, required this.u, required this.now, required this.onOpen, required this.onDetail});

  @override
  Widget build(BuildContext context) {
    final t = u.task;
    final i = t.latest;
    final left = minutesLeft(i.summary);
    final named = isNamed(t);
    return InkWell(
      onTap: onDetail,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 11),
        child: Row(children: [
          AppBadge(i.pkg),
          SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(named ? t.name! : i.title,
                  style: TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600, color: T.text, letterSpacing: -0.4),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              SizedBox(height: 3),
              Text(
                [
                  appName(i.pkg),
                  if (named || byOf(i) == null) ...[if (t.items.length > 1) '${t.items.length}개 묶음'] else byOf(i)!,
                  dayWord(u.signals.last, now),
                ].join(' · '),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: T.muted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ]),
          ),
          SizedBox(width: 8),
          Pill(left != null ? '$left분 남음' : '열기', accent: left != null, onTap: onOpen),
        ]),
      ),
    );
  }
}

/// 추천 구역: 밖에서 가져오는 게 아니라 이 폰에 쌓인 내 기록 중에서, 지금 이어보는 일과 뜻이 가까운 예전 것
class RecSection extends StatelessWidget {
  final List<TaskRec> recs;
  final DateTime now;
  final void Function(TaskRec r) onOpen;
  const RecSection({super.key, required this.recs, required this.now, required this.onOpen});

  @override
  Widget build(BuildContext context) => Section(
        title: '추천',
        count: '예전에 본 것 중에서',
        children: [
          Text('지금 이어보는 일과 이어지는, 2주보다 전에 찾아본 내 기록이에요.', style: T.meta.copyWith(fontSize: 13)),
          SizedBox(height: 4),
          for (final r in recs) ...[
            RecRow(r: r, now: now, onOpen: () => onOpen(r)),
            if (r != recs.last) Hair(),
          ],
        ],
      );
}

/// 추천 한 줄: 예전에 찾아본 기록. 누르면 원래 앱에서 열림.
/// [showTask]: 어느 작업과 이어지는지 셋째 줄에 (홈에선 여러 작업의 추천이 섞여서 필요, 작업 상세에선 뺌)
class RecRow extends StatelessWidget {
  final TaskRec r;
  final DateTime now;
  final VoidCallback onOpen;
  final bool showTask;
  const RecRow({super.key, required this.r, required this.now, required this.onOpen, this.showTask = true});

  @override
  Widget build(BuildContext context) {
    final d = r.rec.doc;
    final by = (d.author ?? '').isNotEmpty ? d.author! : ((d.domain ?? '').isNotEmpty ? d.domain! : null);
    final t = r.task;
    final about = isNamed(t) ? t.name! : r.rec.near.title;
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 11),
        child: Row(children: [
          AppBadge(d.pkg),
          SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.title,
                  style: TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600, color: T.text, letterSpacing: -0.4),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
              SizedBox(height: 3),
              Text([appName(d.pkg), ?by, agoLine(d.ts, now)].join(' · '),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: T.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              if (showTask) ...[
                SizedBox(height: 2),
                Text('‘${clip(plain(about), 16)}’ 관련',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.accent),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ],
            ]),
          ),
          SizedBox(width: 8),
          Pill('열기', onTap: onOpen),
        ]),
      ),
    );
  }
}

/// 줄 사이 가는 선
class Hair extends StatelessWidget {
  const Hair({super.key});
  @override
  Widget build(BuildContext context) => Divider(height: 1, thickness: 1, color: T.border);
}

/// 비어 있을 때의 안내 칸
class EmptyNote extends StatelessWidget {
  final String title;
  final String body;
  const EmptyNote(this.title, this.body, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: T.surface,
          borderRadius: BorderRadius.circular(T.radiusRow),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: T.body.copyWith(fontSize: 15)),
          SizedBox(height: 4),
          Text(body, style: T.meta.copyWith(fontSize: 13)),
        ]),
      );
}
