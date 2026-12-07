import 'package:flutter/material.dart';

import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../data/supported_apps.dart';
import '../logic/clustering.dart';
import '../logic/task_service.dart';
import 'format.dart';
import 'parts.dart';
import 'tokens.dart';

/// 작업 상세. 질문: "이 작업에서 어디까지 봤고, 어디로 돌아가면 돼?" → 가장 큰 것은 멈춘 자리 + 열기.
class TaskDetailScreen extends StatefulWidget {
  final Unfinished task;
  final TaskService tasks;
  const TaskDetailScreen({super.key, required this.task, required this.tasks});

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  TaskService get tasks => widget.tasks;
  // 이 화면에서 작업에서 뺀 항목 (묶음은 부른 화면이 돌아갈 때 다시 만듦)
  final _gone = <ClusterItem>{};
  // 지금 보여 주는 작업: 항목을 빼면 남은 것으로 다시 계산 (멈춘 자리·들른 횟수가 틀려지지 않게)
  late Unfinished _u = widget.task;

  Future<void> _open(BuildContext context, ClusterItem i) async {
    final ok = await NativeBridge.openSource(
        pkg: i.pkg, title: i.title, author: i.author, domain: i.domain, url: await tasks.urlOf(i));
    if (ok) tasks.repo.logUse(Use.open);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('원래 앱을 열지 못했어요')));
    }
  }

  // 길게 누르면 그 항목을 이 작업에서 뺌: 엉뚱한 게 묶였을 때 (12-07). 기록은 안 지움(완전히 지우는 건 기록 화면에서만).
  // 되돌릴 수 있는 일이라 확인 창 대신 '되돌리기'
  Future<void> _detach(ClusterItem i) async {
    final messenger = ScaffoldMessenger.of(context);
    // 하나 남은 걸 빼면 작업이 없어짐 → 그건 아래 '치우기'가 하는 일
    if (_u.task.items.length <= 1) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text("하나 남은 건 뺄 수 없어요. 아래 '치우기'로 작업을 치울 수 있어요.")));
      return;
    }
    await tasks.detach(i);
    _gone.add(i);
    await _recompute();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: const Text('이 작업에서 뺐어요. 기록에는 남아 있어요.'),
        action: SnackBarAction(
          label: '되돌리기',
          onPressed: () async {
            await tasks.detach(i, on: false);
            _gone.remove(i);
            await _recompute();
          },
        ),
      ));
  }

  // 남은 항목으로 위쪽 요약(멈춘 자리·들른 횟수)을 다시 계산
  Future<void> _recompute() async {
    final orig = widget.task.task;
    final left = [for (final i in orig.items) if (!_gone.contains(i)) i];
    // 대표 제목이 빠진 항목의 것이면 남은 것 중 돌아갈 자리의 제목으로
    final g = TaskGroup(orig.title, left)..name = orig.name;
    final shown = left.any((i) => i.title == orig.title) ? g : (TaskGroup(g.latest.title, left)..name = orig.name);
    final u = await tasks.detailOf(shown);
    if (mounted) setState(() => _u = u);
  }

  @override
  Widget build(BuildContext context) {
    final t = _u.task;
    final s = _u.signals;
    final now = DateTime.now();
    final latest = t.latest;
    final items = t.items;
    // 본 것을 날짜별로 (최근 날 먼저), 하루 안에선 최근 것 먼저
    final byDay = <DateTime, List<(ClusterItem, DateTime)>>{};
    for (final i in items) {
      for (final seen in i.seen) {
        byDay.putIfAbsent(dayOf(seen), () => []).add((i, seen));
      }
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final d in days) {
      // 같은 날 같은 제목은 한 줄
      final seenTitles = <String>{};
      byDay[d] = (byDay[d]!..sort((a, b) => b.$2.compareTo(a.$2))).where((e) => seenTitles.add(e.$1.title)).toList();
    }

    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: Text('작업')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(T.pad, 4, T.pad, 32),
        children: [
          Semantics(header: true, child: Text(t.label, style: T.title, maxLines: 3, overflow: TextOverflow.ellipsis)),
          SizedBox(height: 6),
          Text(
            [apps(t.apps), '제목 ${items.length}개', '${dayWord(t.items.first.first, now)}부터'].join(' · '),
            style: T.meta.copyWith(fontSize: 14),
          ),
          SizedBox(height: 20),
          Panel(
            title: '멈춘 자리',
            children: [
              Text(latest.title, style: T.lead, maxLines: 2, overflow: TextOverflow.ellipsis),
              SizedBox(height: 4),
              Text(
                [appName(latest.pkg), if (latest.author != null) latest.author!, if (latest.domain != null) latest.domain!, when(latest.last, now)]
                    .join(' · '),
                style: T.meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              SizedBox(height: 16),
              StopStrip(s: s, now: now, cell: 15, progressText: s.progress == null ? null : latest.summary),
              SizedBox(height: 12),
              Text('${s.visits}번 들렀고 머문 시간은 ${duration(s.dwell)}', style: T.meta.copyWith(color: T.text, fontSize: 13)),
              SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: PrimaryButton('${appName(latest.pkg)}에서 열기', icon: Icons.open_in_new, onPressed: () => _open(context, latest)),
              ),
            ],
          ),
          SizedBox(height: 28),
          Text('본 것', style: T.section),
          SizedBox(height: 4),
          Text('누르면 그 제목으로 원래 앱을 열어요. 잘못 묶인 건 길게 눌러 이 작업에서 빼요(기록에는 남아요).', style: T.meta),
          for (final d in days) ...[
            SizedBox(height: 16),
            Text(dayWord(d, now) == '오늘' || dayWord(d, now) == '어제' ? '${dayWord(d, now)} · ${d.month}월 ${d.day}일' : '${d.month}월 ${d.day}일',
                style: T.meta.copyWith(fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            for (final (i, seen) in byDay[d]!) ...[
              RowCard(
                onTap: () => _open(context, i),
                onLongPress: () => _detach(i),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: T.rowHeight - 20),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(i.title, style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                          SizedBox(height: 2),
                          Text(
                            [appName(i.pkg), if (i.author != null) i.author!, if (i.domain != null) i.domain!].join(' · '),
                            style: T.meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 8),
                    Text('${two(seen.hour)}:${two(seen.minute)}', style: T.meta.copyWith(fontFeatures: T.tabular)),
                    SizedBox(width: 10),
                  ]),
                ),
              ),
              SizedBox(height: 8),
            ],
          ],
          SizedBox(height: 20),
          Row(children: [
            SecondaryButton('나중에 (내일 다시)', onPressed: () async {
              await tasks.snooze(t);
              if (context.mounted) Navigator.pop(context);
            }),
            Spacer(),
            TextButton(
              onPressed: () async {
                await tasks.dismiss(t);
                if (context.mounted) Navigator.pop(context);
              },
              style: TextButton.styleFrom(foregroundColor: T.negative, minimumSize: Size(0, T.controlHeight)),
              child: Text('치우기'),
            ),
          ]),
          SizedBox(height: 6),
          Text('치우면 이어보기에서 빠져요. 이 작업에 새로 본 게 생기면 다시 나타나요. 기록은 지우지 않아요.', style: T.meta),
        ],
      ),
    );
  }
}
