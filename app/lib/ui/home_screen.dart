import 'dart:async';

import 'package:flutter/material.dart';

import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../logic/embedding_service.dart';
import '../logic/task_service.dart';
import 'capture_list_screen.dart';
import 'format.dart';
import 'parts.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'task_detail_screen.dart';
import 'task_screen.dart';
import 'tokens.dart';

/// 이어보기 홈. 질문: "지금 이어서 할 만한 하다 만 일은 뭐야?" → 가장 큰 것은 이어보기 첫 카드.
class HomeScreen extends StatefulWidget {
  final CaptureRepository repo;
  final EmbeddingService embed;
  final TaskService tasks;
  const HomeScreen({super.key, required this.repo, required this.embed, required this.tasks});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _cap = 5; // 이어보기 기본으로 보이는 줄 수
  HomeData? _data;
  String? _error;
  bool _serviceOn = true;
  bool _showAll = false;
  StreamSubscription<int>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = NativeBridge.inserts().listen((_) => widget.embed.index());
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load(force: true);
  }

  Future<void> _load({bool force = false}) async {
    try {
      await widget.embed.index(); // 새 제목에 벡터를 채워야 묶기에 들어감
      final d = await widget.tasks.home(force: force);
      final on = await NativeBridge.isServiceEnabled();
      if (mounted) {
        setState(() {
          _data = d;
          _serviceOn = on;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    _load();
  }

  Future<void> _open(TaskGroup t) async {
    final i = t.latest;
    final ok = await NativeBridge.openSource(pkg: i.pkg, title: i.title, author: i.author, domain: i.domain);
    if (!ok && mounted) _toast('원래 앱을 열지 못했어요');
  }

  Future<void> _snooze(TaskGroup t) async {
    await widget.tasks.snooze(t);
    await _load();
    _toast('내일 다시 보여줄게요', undo: () async {
      await widget.tasks.unsnooze(t);
      _load();
    });
  }

  Future<void> _dismiss(TaskGroup t) async {
    await widget.tasks.dismiss(t);
    await _load();
    _toast('이어보기에서 뺐어요', undo: () async {
      await widget.tasks.undismiss(t);
      _load();
    });
  }

  void _toast(String msg, {VoidCallback? undo}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        action: undo == null ? null : SnackBarAction(label: '되돌리기', textColor: Colors.white, onPressed: undo),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: T.pad,
        title: const Row(children: [LoopMark(), SizedBox(width: 10), Text('룹시')]),
        actions: [
          IconButton(
            tooltip: '기억 검색',
            icon: const Icon(Icons.search),
            onPressed: () => _push(SearchScreen(repo: widget.repo, embed: widget.embed, tasks: widget.tasks)),
          ),
          IconButton(
            tooltip: '수집 기록',
            icon: const Icon(Icons.history),
            onPressed: () => _push(CaptureListScreen(repo: widget.repo, embed: widget.embed, tasks: widget.tasks)),
          ),
          IconButton(
            tooltip: '설정',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _push(SettingsScreen(repo: widget.repo, embed: widget.embed)),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: T.text,
        onRefresh: () => _load(force: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(T.pad, 8, T.pad, 32),
          children: [
            if (!_serviceOn) ...[_offNotice(), const SizedBox(height: T.gap)],
            if (_error != null)
              Text('불러오지 못했어요: $_error', style: T.meta)
            else if (d == null)
              const Padding(padding: EdgeInsets.only(top: 120), child: Center(child: CircularProgressIndicator(color: T.text)))
            else ...[
              _greeting(d),
              const SizedBox(height: 24),
              _counts(d),
              const SizedBox(height: T.gap),
              _resume(d),
              if (d.snoozed.isNotEmpty) ...[const SizedBox(height: T.gap), _later(d)],
            ],
          ],
        ),
      ),
    );
  }

  // 수집이 꺼지면 아무것도 안 모임 (10-29에 이틀 동안 모르고 지나감)
  Widget _offNotice() => Container(
        decoration: BoxDecoration(
          color: T.noticeBg,
          border: Border.all(color: T.noticeBorder),
          borderRadius: BorderRadius.circular(T.radiusRow),
        ),
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(children: [
          const Expanded(
            child: Text('수집이 꺼져 있어요. 지금은 아무것도 기록되지 않아요.',
                style: TextStyle(fontSize: 13, color: T.noticeInk, height: 1.4)),
          ),
          TextButton(
            onPressed: NativeBridge.openAccessibilitySettings,
            style: TextButton.styleFrom(foregroundColor: T.noticeInk, minimumSize: const Size(0, 44)),
            child: const Text('켜기', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      );

  // 인사말 = 오늘의 사실 한 줄 (h1)
  Widget _greeting(HomeData d) {
    final top = d.unfinished.isEmpty ? null : d.unfinished.first;
    final line = top == null
        ? (d.snoozed.isEmpty ? '지금은 이어볼 일이 없어요' : '나중에로 미뤄 둔 것만 있어요')
        : '${dayWord(top.signals.last, d.now)} 보던 ‘${clip(plain(top.task.title), 16)}’, 이어볼까요?';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(header: true, child: Text(line, style: T.greeting)),
      const SizedBox(height: 6),
      Text(dateLine(d.now), style: T.meta.copyWith(fontSize: 14)),
    ]);
  }

  // 2×2 숫자 칸: 라벨, 보통 굵기 숫자, 짧은 설명. 증감 없음.
  Widget _counts(HomeData d) {
    final nextLater = d.snoozed.isEmpty ? null : d.snoozed.first.snoozedUntil!;
    final cells = [
      ('하다 만 일', d.unfinished.length, '20분 넘게 멈춘 것'),
      ('나중에', d.snoozed.length, nextLater == null ? '미뤄 둔 것 없음' : '다음은 ${when(nextLater, d.now)}'),
      ('오늘 본 화면', d.seenToday, _serviceOn ? '지금도 모으는 중' : '수집 꺼짐'),
      ('이번 주 작업', d.tasksThisWeek, '2개 이상 묶인 것'),
    ];
    Widget cell((String, int, String) c) => Expanded(
          child: Container(
            height: 108,
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(color: T.surface, borderRadius: BorderRadius.circular(T.radiusPanel)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.$1, style: T.meta.copyWith(fontSize: 13)),
              const Spacer(),
              Text('${c.$2}', style: T.kpi),
              const SizedBox(height: 4),
              Text(c.$3, style: T.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        );
    return Column(children: [
      Row(children: [cell(cells[0]), const SizedBox(width: T.gap), cell(cells[1])]),
      const SizedBox(height: T.gap),
      Row(children: [cell(cells[2]), const SizedBox(width: T.gap), cell(cells[3])]),
    ]);
  }

  Widget _resume(HomeData d) {
    final list = d.unfinished;
    final shown = _showAll ? list : list.take(_cap).toList();
    // 개수는 위 칸에 있으니 여기선 안 보여줌 (한 숫자는 한 곳에)
    return Panel(
      title: '이어보기',
      trailing: TextButton(
        onPressed: () => _push(TaskScreen(tasks: widget.tasks)),
        style: TextButton.styleFrom(foregroundColor: T.text, minimumSize: const Size(0, 32)),
        child: const Text('전체 작업'),
      ),
      children: [
        if (list.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              border: Border.all(color: T.control),
              borderRadius: BorderRadius.circular(T.radiusRow),
            ),
            child: const Text('20분 넘게 손 놓은 작업이 생기면 여기에 떠요. 방금 보던 건 아직 하는 중으로 봐요.',
                style: T.meta),
          )
        else ...[
          _leadCard(shown.first, d.now),
          for (final u in shown.skip(1)) ...[const SizedBox(height: 8), _row(u, d.now)],
          if (list.length > _cap)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextButton(
                onPressed: () => setState(() => _showAll = !_showAll),
                style: TextButton.styleFrom(foregroundColor: T.text, minimumSize: const Size.fromHeight(40)),
                child: Text(_showAll ? '접기' : '${list.length - _cap}개 더 보기'),
              ),
            ),
        ],
      ],
    );
  }

  // 첫 카드: 화면의 질문에 답하는 가장 큰 덩어리. 멈춘 자리 + 열기/나중에/치우기
  Widget _leadCard(Unfinished u, DateTime now) {
    final t = u.task;
    final latest = t.latest;
    return RowCard(
      onTap: () => _push(TaskDetailScreen(task: u, tasks: widget.tasks)),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t.title, style: T.lead, maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 4),
        Text(
          [apps(t.apps), if (t.items.length > 1) '제목 ${t.items.length}개', when(u.signals.last, now)].join(' · '),
          style: T.meta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 14),
        StopStrip(s: u.signals, now: now, progressText: u.signals.progress == null ? null : latest.summary),
        const SizedBox(height: 14),
        Row(children: [
          PrimaryButton('열기', icon: Icons.open_in_new, onPressed: () => _open(t)),
          const SizedBox(width: 8),
          SecondaryButton('나중에', onPressed: () => _snooze(t)),
          const Spacer(),
          TextButton(
            onPressed: () => _dismiss(t),
            style: TextButton.styleFrom(foregroundColor: T.muted, minimumSize: const Size(0, T.controlHeight)),
            child: const Text('치우기'),
          ),
        ]),
      ]),
    );
  }

  Widget _row(Unfinished u, DateTime now) {
    final t = u.task;
    return RowCard(
      onTap: () => _push(TaskDetailScreen(task: u, tasks: widget.tasks)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: T.rowHeight - 20),
        child: Row(children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.title, style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  [apps(t.apps), if (t.items.length > 1) '${t.items.length}개', dayWord(u.signals.last, now)].join(' · '),
                  style: T.meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _open(t),
            style: TextButton.styleFrom(foregroundColor: T.text, minimumSize: const Size(48, 44)),
            child: const Text('열기', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          PopupMenuButton<String>(
            tooltip: '더보기',
            icon: const Icon(Icons.more_vert, size: 20),
            onSelected: (v) => v == 'later' ? _snooze(t) : _dismiss(t),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'later', child: Text('나중에 (내일 다시)')),
              PopupMenuItem(value: 'dismiss', child: Text('치우기')),
            ],
          ),
        ]),
      ),
    );
  }

  Widget _later(HomeData d) => Panel(
        title: '나중에',
        count: '${d.snoozed.length}',
        children: [
          for (final u in d.snoozed) ...[
            RowCard(
              onTap: () => _push(TaskDetailScreen(task: u, tasks: widget.tasks)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: T.rowHeight - 20),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(u.task.title, style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text('${when(u.snoozedUntil!, d.now)}에 다시 보여줌', style: T.meta),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await widget.tasks.unsnooze(u.task);
                      _load();
                    },
                    style: TextButton.styleFrom(foregroundColor: T.text, minimumSize: const Size(48, 44)),
                    child: const Text('지금 보기', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ]),
              ),
            ),
            if (u != d.snoozed.last) const SizedBox(height: 8),
          ],
        ],
      );
}
