import 'package:flutter/material.dart';

import '../data/native_bridge.dart';
import '../data/supported_apps.dart';
import '../logic/clustering.dart';
import '../logic/task_service.dart';
import 'format.dart';
import 'parts.dart';
import 'tokens.dart';

/// 작업 상세. 질문: "이 작업에서 어디까지 봤고, 어디로 돌아가면 돼?" → 가장 큰 것은 멈춘 자리 + 열기.
class TaskDetailScreen extends StatelessWidget {
  final Unfinished task;
  final TaskService tasks;
  const TaskDetailScreen({super.key, required this.task, required this.tasks});

  Future<void> _open(BuildContext context, ClusterItem i) async {
    final ok = await NativeBridge.openSource(pkg: i.pkg, title: i.title, author: i.author, domain: i.domain);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('원래 앱을 열지 못했어요')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = task.task;
    final s = task.signals;
    final now = DateTime.now();
    final latest = t.latest;
    // 본 것을 날짜별로 (최근 날 먼저), 하루 안에선 최근 것 먼저
    final byDay = <DateTime, List<(ClusterItem, DateTime)>>{};
    for (final i in t.items) {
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
      appBar: AppBar(titleSpacing: 0, title: const Text('작업')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(T.pad, 4, T.pad, 32),
        children: [
          Semantics(header: true, child: Text(t.title, style: T.title, maxLines: 3, overflow: TextOverflow.ellipsis)),
          const SizedBox(height: 6),
          Text(
            [apps(t.apps), '제목 ${t.items.length}개', '${dayWord(t.items.first.first, now)}부터'].join(' · '),
            style: T.meta.copyWith(fontSize: 14),
          ),
          const SizedBox(height: 20),
          Panel(
            title: '멈춘 자리',
            children: [
              Text(latest.title, style: T.lead, maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Text(
                [appName(latest.pkg), if (latest.author != null) latest.author!, if (latest.domain != null) latest.domain!, when(latest.last, now)]
                    .join(' · '),
                style: T.meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 16),
              StopStrip(s: s, now: now, cell: 15, progressText: s.progress == null ? null : latest.summary),
              const SizedBox(height: 12),
              Text('${s.visits}번 들렀고 머문 시간은 ${duration(s.dwell)}', style: T.meta.copyWith(color: T.text, fontSize: 13)),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: PrimaryButton('${appName(latest.pkg)}에서 열기', icon: Icons.open_in_new, onPressed: () => _open(context, latest)),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Text('본 것', style: T.section),
          const SizedBox(height: 4),
          Text('누르면 그 제목으로 원래 앱을 열어요', style: T.meta),
          for (final d in days) ...[
            const SizedBox(height: 16),
            Text(dayWord(d, now) == '오늘' || dayWord(d, now) == '어제' ? '${dayWord(d, now)} · ${d.month}월 ${d.day}일' : '${d.month}월 ${d.day}일',
                style: T.meta.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            for (final (i, seen) in byDay[d]!) ...[
              RowCard(
                onTap: () => _open(context, i),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: T.rowHeight - 20),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(i.title, style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Text(
                            [appName(i.pkg), if (i.author != null) i.author!, if (i.domain != null) i.domain!].join(' · '),
                            style: T.meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${two(seen.hour)}:${two(seen.minute)}', style: T.meta.copyWith(fontFeatures: T.tabular)),
                    const SizedBox(width: 10),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
          const SizedBox(height: 20),
          Row(children: [
            SecondaryButton('나중에 (내일 다시)', onPressed: () async {
              await tasks.snooze(t);
              if (context.mounted) Navigator.pop(context);
            }),
            const Spacer(),
            TextButton(
              onPressed: () async {
                await tasks.dismiss(t);
                if (context.mounted) Navigator.pop(context);
              },
              style: TextButton.styleFrom(foregroundColor: T.negative, minimumSize: const Size(0, T.controlHeight)),
              child: const Text('치우기'),
            ),
          ]),
          const SizedBox(height: 6),
          Text('치우면 이어보기에서 빠져요. 이 작업에 새로 본 게 생기면 다시 나타나요. 기록은 지우지 않아요.', style: T.meta),
        ],
      ),
    );
  }
}
