import 'dart:async';

import 'package:flutter/material.dart';

import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../logic/embedding_service.dart';
import '../logic/task_service.dart';
import '../logic/todo_service.dart';
import 'capture_list_screen.dart';
import 'format.dart';
import 'parts.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'task_detail_screen.dart';
import 'task_screen.dart';
import 'todo_detail_screen.dart';
import 'todo_list_screen.dart';
import 'todo_section.dart';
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
  late final TodoService _todoSvc = TodoService(widget.repo, widget.embed);
  TodoView _todo = TodoView.empty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 앱이 앞에 있을 때만 바로 계산. 뒤에 있을 땐 다시 열 때(_load) 한꺼번에 채움
    // (10-30 측정: 뒤에서도 기록마다 임베딩을 돌려서 인스타 피드 2분에 CPU 16초)
    _sub = NativeBridge.inserts().listen((_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) widget.embed.index();
    });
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
      // 벡터가 이미 있는 것만으로 먼저 보여주고, 밀린 제목을 채운 뒤 새로 생겼으면 다시 묶음.
      // 전엔 다 채운 뒤에 보여줘서 사흘 만에 열면 1분 넘게 빈 화면이었음 (11-02 S25)
      final before = widget.embed.indexed;
      var d = await _show(force: force);
      await widget.embed.index(); // 새 제목에 벡터를 채워야 묶기에 들어감
      if (widget.embed.indexed != before) d = await _show(force: true);
      // 보이는 작업만 이름 받기 (설정에서 켰을 때만, 실패하면 대표 제목 그대로)
      final named = await widget.tasks.nameTasks([...d.unfinished.take(10), ...d.snoozed].map((u) => u.task));
      if (named > 0 && mounted) setState(() {});
      await _loadTodos();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  // 말해 놓은 일: 토글이 켜져 있을 때만. 보여 준 뒤 새로 잡힘 표시는 '봄'으로 바꿈
  Future<void> _loadTodos() async {
    try {
      final groups = await widget.tasks.load();
      final fg = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
      final v = await _todoSvc.load(groups, foreground: fg);
      if (!mounted) return;
      setState(() => _todo = v);
      final fresh = [for (final t in v.items) if (t.state == 'new') t.id];
      if (fresh.isNotEmpty) await _todoSvc.repo.markSeen(fresh);
    } catch (_) {
      // 이 칸만 못 그림. 홈은 그대로
    }
  }

  Future<void> _todoState(int id, String state) async {
    final old = _todo.items.where((t) => t.id == id).firstOrNull;
    if (old == null) return;
    await _todoSvc.repo.setState(id, state);
    if (!mounted) return;
    setState(() => _todo = TodoView([for (final t in _todo.items) if (t.id != id) t], _todo.links));
    _toast(state == 'done' ? '했음으로 표시했어요' : '치웠어요', undo: () async {
      await _todoSvc.repo.setState(id, old.state);
      if (!mounted || _todo.items.any((t) => t.id == id)) return;
      final back = [..._todo.items, old]..sort((a, b) => b.ts.compareTo(a.ts));
      setState(() => _todo = TodoView(back, _todo.links));
    });
  }

  Future<void> _openTodo(int id) async {
    final t = _todo.items.where((t) => t.id == id).firstOrNull;
    if (t == null) return;
    final g = _todo.links[id];
    final s = await Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (_) => TodoDetailScreen(
        todo: t,
        taskLabel: g?.label,
        onOpenTask: g == null ? null : () => _openTodoTask(id),
      ),
    ));
    if (s == 'done' || s == 'dismissed') await _todoState(id, s!);
  }

  Future<void> _openTodoTask(int id) async {
    final g = _todo.links[id];
    if (g == null) return;
    final u = await widget.tasks.detailOf(g);
    if (mounted) _push(TaskDetailScreen(task: u, tasks: widget.tasks));
  }

  Future<HomeData> _show({required bool force}) async {
    final d = await widget.tasks.home(force: force);
    final on = await NativeBridge.isServiceEnabled();
    if (mounted) {
      setState(() {
        _data = d;
        _serviceOn = on;
        _error = null;
      });
    }
    return d;
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    _load();
  }

  Future<void> _open(TaskGroup t) async {
    final i = t.latest;
    final ok = await NativeBridge.openSource(
        pkg: i.pkg, title: i.title, author: i.author, domain: i.domain, url: await widget.tasks.urlOf(i));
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
        action: undo == null ? null : SnackBarAction(label: '되돌리기', onPressed: undo),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: T.pad,
        title: Row(children: [LoopMark(), SizedBox(width: 10), Text('룹시')]),
        actions: [
          IconButton(
            tooltip: '기억 검색',
            icon: Icon(Icons.search),
            onPressed: () => _push(SearchScreen(repo: widget.repo, embed: widget.embed, tasks: widget.tasks)),
          ),
          IconButton(
            tooltip: '수집 기록',
            icon: Icon(Icons.history),
            onPressed: () => _push(CaptureListScreen(repo: widget.repo, embed: widget.embed, tasks: widget.tasks)),
          ),
          IconButton(
            tooltip: '설정',
            icon: Icon(Icons.settings_outlined),
            onPressed: () => _push(SettingsScreen(repo: widget.repo, embed: widget.embed, tasks: widget.tasks)),
          ),
          SizedBox(width: 4),
        ],
        // 밀린 새 기록에 벡터 채우는 중 (그동안 화면은 전에 정리된 것으로 보임)
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(2),
          child: ListenableBuilder(
            listenable: widget.embed,
            builder: (_, _) => widget.embed.indexing && _data != null
                ? LinearProgressIndicator(minHeight: 2, color: T.text, backgroundColor: Colors.transparent)
                : SizedBox(height: 2),
          ),
        ),
      ),
      body: RefreshIndicator(
        color: T.text,
        onRefresh: () => _load(force: true),
        child: ListView(
          padding: EdgeInsets.fromLTRB(T.pad, 8, T.pad, 32),
          children: [
            if (!_serviceOn) ...[_offNotice(), SizedBox(height: T.gap)],
            if (_error != null)
              Text('불러오지 못했어요: $_error', style: T.meta)
            else if (d == null)
              Padding(padding: EdgeInsets.only(top: 120), child: Center(child: CircularProgressIndicator(color: T.text)))
            else ...[
              _greeting(d),
              SizedBox(height: 14),
              _counts(d),
              SizedBox(height: 20),
              _resume(d),
              ...[
                // 남은 할 일이 0개여도 칸은 둠: '전체 할 일'에서 잘못 치운 걸 되살릴 길
                SizedBox(height: T.gap),
                TodoSection(
                  items: _todo.items,
                  links: {for (final e in _todo.links.entries) e.key: e.value.label},
                  onDone: (id) => _todoState(id, 'done'),
                  onDismiss: (id) => _todoState(id, 'dismissed'),
                  onOpenTask: _openTodoTask,
                  onOpen: _openTodo,
                  onAll: () => _push(TodoListScreen(
                    repo: _todoSvc.repo,
                    links: {for (final e in _todo.links.entries) e.key: e.value.label},
                    onOpenTask: _openTodoTask,
                  )),
                ),
              ],
              if (d.snoozed.isNotEmpty) ...[SizedBox(height: T.gap), _later(d)],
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
        padding: EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(children: [
          Expanded(
            child: Text('수집이 꺼져 있어요. 지금은 아무것도 기록되지 않아요.',
                style: TextStyle(fontSize: 13, color: T.noticeInk, height: 1.4)),
          ),
          TextButton(
            onPressed: NativeBridge.openAccessibilitySettings,
            style: TextButton.styleFrom(foregroundColor: T.noticeInk, minimumSize: Size(0, 44)),
            child: Text('켜기', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      );

  // 인사말 = 오늘의 사실 한 줄 (h1)
  Widget _greeting(HomeData d) {
    final top = d.unfinished.isEmpty ? null : d.unfinished.first;
    final line = top == null
        ? (d.snoozed.isEmpty ? '지금은 이어볼 일이 없어요' : '나중에로 미뤄 둔 것만 있어요')
        : '${dayWord(top.signals.last, d.now)} 보던 ‘${clip(plain(top.task.label), 16)}’, 이어볼까요?';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(header: true, child: Text(line, style: T.greeting)),
      SizedBox(height: 6),
      Text(dateLine(d.now), style: T.meta.copyWith(fontSize: 14)),
    ]);
  }

  // 숫자는 한 줄로 (11-02 검증: 2×2 숫자 칸이 화면 위 절반을 차지하고 "이번 주 작업 469"는 뜻이 안 읽혔음)
  Widget _counts(HomeData d) {
    final bold = T.meta.copyWith(fontSize: 15, color: T.text, fontWeight: FontWeight.w600);
    final parts = <(String, int?)>[
      ('하다 만 일 ', d.unfinished.length),
      if (d.snoozed.isNotEmpty) ('나중에 ', d.snoozed.length),
      if (_serviceOn) ('오늘 ', d.seenToday) else ('수집 꺼짐', null),
    ];
    return Text.rich(
      TextSpan(style: T.meta.copyWith(fontSize: 15), children: [
        for (final (i, p) in parts.indexed) ...[
          if (i > 0) const TextSpan(text: ' · '),
          TextSpan(text: p.$1),
          if (p.$2 != null) TextSpan(text: '${p.$2}', style: bold),
          if (p.$1 == '오늘 ') const TextSpan(text: '개 모음'),
        ],
      ]),
    );
  }

  Widget _resume(HomeData d) {
    final list = d.unfinished;
    final shown = _showAll ? list : list.take(_cap).toList();
    // 개수는 위 요약 줄에 있으니 여기선 안 보여줌 (한 숫자는 한 곳에)
    return Panel(
      title: '이어보기',
      trailing: TextButton(
        onPressed: () => _push(TaskScreen(tasks: widget.tasks)),
        style: TextButton.styleFrom(foregroundColor: T.text, minimumSize: Size(0, 32)),
        child: Text('전체 작업'),
      ),
      children: [
        if (list.isEmpty)
          Container(
            padding: EdgeInsets.all(14),
            decoration: BoxDecoration(
              border: Border.all(color: T.control),
              borderRadius: BorderRadius.circular(T.radiusRow),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('이어볼 작업 없음', style: T.body),
              SizedBox(height: 4),
              Text('20분 넘게 손 놓은 작업이 생기면 여기에 떠요. 방금 보던 건 아직 하는 중으로 봐요.', style: T.meta),
            ]),
          )
        else ...[
          _leadCard(shown.first, d.now),
          for (final u in shown.skip(1)) ...[SizedBox(height: 8), _row(u, d.now)],
          if (list.length > _cap)
            Padding(
              padding: EdgeInsets.only(top: 8),
              child: TextButton(
                onPressed: () => setState(() => _showAll = !_showAll),
                style: TextButton.styleFrom(foregroundColor: T.text, minimumSize: Size.fromHeight(40)),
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
      padding: EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t.label, style: T.lead, maxLines: 2, overflow: TextOverflow.ellipsis),
        SizedBox(height: 4),
        Text(
          [apps(t.apps), if (t.items.length > 1) '제목 ${t.items.length}개', when(u.signals.last, now)].join(' · '),
          style: T.meta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        SizedBox(height: 14),
        StopStrip(s: u.signals, now: now, progressText: u.signals.progress == null ? null : latest.summary),
        SizedBox(height: 14),
        Row(children: [
          PrimaryButton('열기', icon: Icons.open_in_new, onPressed: () => _open(t)),
          SizedBox(width: 8),
          SecondaryButton('나중에', onPressed: () => _snooze(t)),
          Spacer(),
          TextButton(
            onPressed: () => _dismiss(t),
            style: TextButton.styleFrom(foregroundColor: T.muted, minimumSize: Size(0, T.controlHeight)),
            child: Text('치우기'),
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
        constraints: BoxConstraints(minHeight: T.rowHeight - 20),
        child: Row(children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.label, style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                SizedBox(height: 2),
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
            style: TextButton.styleFrom(foregroundColor: T.text, minimumSize: Size(48, 44)),
            child: Text('열기', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          PopupMenuButton<String>(
            tooltip: '더보기',
            icon: Icon(Icons.more_vert, size: 20),
            onSelected: (v) => v == 'later' ? _snooze(t) : _dismiss(t),
            itemBuilder: (_) => [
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
                constraints: BoxConstraints(minHeight: T.rowHeight - 20),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(u.task.label, style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                        SizedBox(height: 2),
                        Text('${when(u.snoozedUntil!, d.now)}에 다시 보여줌', style: T.meta),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await widget.tasks.unsnooze(u.task);
                      _load();
                    },
                    style: TextButton.styleFrom(foregroundColor: T.text, minimumSize: Size(48, 44)),
                    child: Text('지금 보기', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ]),
              ),
            ),
            if (u != d.snoozed.last) SizedBox(height: 8),
          ],
        ],
      );
}
