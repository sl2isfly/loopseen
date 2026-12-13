import 'dart:async';

import 'package:flutter/material.dart';

import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../data/todo_repository.dart';
import '../logic/embedding_service.dart';
import '../logic/task_service.dart';
import '../logic/todo_service.dart';
import 'format.dart';
import 'home_parts.dart';
import 'parts.dart';
import 'task_detail_screen.dart';
import 'todo_detail_screen.dart';
import 'todo_list_screen.dart';
import 'todo_section.dart';
import 'tokens.dart';

/// 이어보기 홈. 질문: "지금 이어서 할 만한 하다 만 일은 뭐야?" → 가장 큰 것은 이어보기 첫 카드.
class HomeScreen extends StatefulWidget {
  final CaptureRepository repo;
  final EmbeddingService embed;
  final TaskService tasks;
  final VoidCallback? onSearch; // 검색창을 누르면 검색 탭으로
  const HomeScreen({super.key, required this.repo, required this.embed, required this.tasks, this.onSearch});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _cap = 3; // 첫 카드 아래 '더 이어볼 것'에 기본으로 보이는 줄 수
  HomeData? _data;
  String? _error;
  bool _serviceOn = true;
  bool _showAll = false;
  StreamSubscription<int>? _sub;
  late final TodoService _todoSvc = TodoService(widget.repo);
  List<Todo> _todo = const [];
  List<TaskRec> _recs = const []; // 추천: 예전에 찾아본 관련 기록 (홈을 그린 뒤에 채움)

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
      await _loadRecs(d);
      // 보이는 작업만 이름 받기 (설정에서 켰을 때만, 실패하면 대표 제목 그대로)
      final named = await widget.tasks.nameTasks([...d.unfinished.take(10), ...d.snoozed].map((u) => u.task));
      if (named > 0 && mounted) setState(() {});
      // 같은 큰 주제의 작업 합치기 (이름 짓기를 켠 경우만, 서버가 이름들을 보고 골라 줌)
      if (await widget.tasks.mergeTopics()) {
        d = await _show(force: false);
        await _loadRecs(d); // 합쳐진 작업 기준으로 다시
      }
      await _loadTodos();
      // 피드 묶기까지 끝난 뒤: '나중에'로 미뤄 둔 피드 작업이 있으면 보이게
      await _show(force: false, all: true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  // 추천: 이어볼 작업들과 이어지는 예전 기록. 홈을 먼저 그린 뒤에 찾고, 못 찾아도 홈은 그대로
  Future<void> _loadRecs(HomeData d) async {
    try {
      final v = await widget.tasks.recommend(d.unfinished.map((u) => u.task));
      if (mounted) setState(() => _recs = v);
    } catch (e) {
      debugPrint('recommend failed: ${e.runtimeType}');
      if (mounted) setState(() => _recs = const []);
    }
  }

  Future<void> _openRec(TaskRec r) async {
    final doc = r.rec.doc;
    final ok = await NativeBridge.openSource(
        pkg: doc.pkg, title: doc.title, author: doc.author, domain: doc.domain, url: doc.url);
    if (ok) widget.repo.logUse(Use.recOpen);
    if (!ok && mounted) _toast('원래 앱을 열지 못했어요');
  }

  // 말해 놓은 일: 토글이 켜져 있을 때만. 보여 준 뒤 새로 잡힘 표시는 '봄'으로 바꿈
  Future<void> _loadTodos() async {
    try {
      final v = await _todoSvc.load();
      if (!mounted) return;
      setState(() => _todo = v);
      final fresh = [for (final t in v) if (t.state == 'new') t.id];
      if (fresh.isNotEmpty) await _todoSvc.repo.markSeen(fresh);
    } catch (_) {
      // 이 칸만 못 그림. 홈은 그대로
    }
  }

  Future<void> _todoState(int id, String state) async {
    final old = _todo.where((t) => t.id == id).firstOrNull;
    if (old == null) return;
    await _todoSvc.repo.setState(id, state);
    if (state == 'done') widget.repo.logUse(Use.todoDone);
    if (!mounted) return;
    setState(() => _todo = [for (final t in _todo) if (t.id != id) t]);
    _toast(state == 'done' ? '했음으로 표시했어요' : '치웠어요', undo: () async {
      await _todoSvc.repo.setState(id, old.state);
      if (!mounted || _todo.any((t) => t.id == id)) return;
      setState(() => _todo = [..._todo, old]..sort((a, b) => b.ts.compareTo(a.ts)));
    });
  }

  Future<void> _openTodo(int id) async {
    final t = _todo.where((t) => t.id == id).firstOrNull;
    if (t == null) return;
    final s = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => TodoDetailScreen(todo: t)));
    if (s == 'done' || s == 'dismissed') await _todoState(id, s!);
  }

  Future<HomeData> _show({required bool force, bool all = false}) async {
    final d = await widget.tasks.home(force: force, all: all);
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
    if (ok) widget.repo.logUse(Use.open);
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
        title: Text.rich(
          TextSpan(text: '룹시', children: [TextSpan(text: '.', style: TextStyle(color: T.accent))]),
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.6),
        ),
        actions: [
          if (d != null)
            Padding(
              padding: EdgeInsets.only(right: T.pad),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(color: _serviceOn ? T.accent : T.control, shape: BoxShape.circle),
                ),
                SizedBox(width: 7),
                Text(_serviceOn ? '오늘 ${d.seenToday}개 모음' : '수집 꺼짐',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.muted, fontFeatures: T.tabular)),
              ]),
            ),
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
          padding: EdgeInsets.fromLTRB(T.pad, 10, T.pad, 36),
          children: [
            if (!_serviceOn) ...[OffNotice(onTurnOn: NativeBridge.openAccessibilitySettings), SizedBox(height: T.gap)],
            if (d != null && _error == null) ...[_greeting(d), SizedBox(height: 18)],
            SearchPill(onTap: widget.onSearch),
            SizedBox(height: 20),
            if (_error != null)
              Text('불러오지 못했어요: $_error', style: T.meta)
            else if (d == null)
              Padding(padding: EdgeInsets.only(top: 100), child: Center(child: CircularProgressIndicator(color: T.text)))
            else ...[
              _resume(d),
              if (_recs.isNotEmpty && d.unfinished.isNotEmpty) ...[
                SizedBox(height: 22),
                RecSection(recs: _recs, now: d.now, onOpen: _openRec),
              ],
              // 남은 할 일이 0개여도 칸은 둠: '전체 할 일'에서 잘못 치운 걸 되살릴 길
              SizedBox(height: 22),
              TodoSection(
                items: _todo,
                onDone: (id) => _todoState(id, 'done'),
                onDismiss: (id) => _todoState(id, 'dismissed'),
                onOpen: _openTodo,
                onAll: () => _push(TodoListScreen(repo: _todoSvc.repo)),
              ),
              if (d.snoozed.isNotEmpty) ...[SizedBox(height: 22), _later(d)],
            ],
          ],
        ),
      ),
    );
  }

  // 인사말 = 오늘의 사실 (h1). 무엇을 보던 건지는 아래 첫 카드가 말함
  Widget _greeting(HomeData d) {
    final top = d.unfinished.isEmpty ? null : d.unfinished.first;
    if (top == null) return Greeting(d.snoozed.isEmpty ? '지금은 이어볼 일이\n없어요' : '나중에로 미뤄 둔 것만\n있어요');
    return Greeting('${dayWord(top.signals.last, d.now)} 보던 것,', second: '이어볼까요?');
  }

  Widget _resume(HomeData d) {
    final list = d.unfinished;
    if (list.isEmpty) {
      return EmptyNote('이어볼 작업 없음', '20분 넘게 손 놓은 작업이 생기면 여기에 떠요. 방금 보던 건 아직 하는 중으로 봐요.');
    }
    final rest = list.skip(1).toList();
    final shown = _showAll ? rest : rest.take(_cap).toList();
    void detail(Unfinished u) => _push(TaskDetailScreen(task: u, tasks: widget.tasks));
    final first = list.first;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LeadCard(
        u: first,
        now: d.now,
        onOpen: () => _open(first.task),
        onDetail: () => detail(first),
        onSnooze: () => _snooze(first.task),
        onDismiss: () => _dismiss(first.task),
      ),
      if (rest.isNotEmpty) ...[
        SizedBox(height: 22),
        Section(
          title: '더 이어볼 것',
          trailing: rest.length <= _cap
              ? null
              : TextButton(
                  onPressed: () => setState(() => _showAll = !_showAll),
                  style: TextButton.styleFrom(foregroundColor: T.muted, minimumSize: Size(0, 40)),
                  child: Text(_showAll ? '접기' : '${rest.length}개 모두 보기',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                ),
          children: [
            for (final u in shown) ...[
              ResumeRow(u: u, now: d.now, onOpen: () => _open(u.task), onDetail: () => detail(u)),
              if (u != shown.last) Hair(),
            ],
          ],
        ),
      ],
    ]);
  }

  Widget _later(HomeData d) => Section(
        title: '나중에 보기로 한 것',
        count: '${d.snoozed.length}',
        children: [
          for (final u in d.snoozed) ...[
            InkWell(
              onTap: () => _push(TaskDetailScreen(task: u, tasks: widget.tasks)),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 11),
                child: Row(children: [
                  AppBadge(u.task.latest.pkg),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(isNamed(u.task) ? u.task.name! : u.task.latest.title,
                          style: TextStyle(
                              fontSize: 16, height: 1.3, fontWeight: FontWeight.w600, color: T.text, letterSpacing: -0.4),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      SizedBox(height: 3),
                      Text('${friendlyTime(u.snoozedUntil!, d.now)}에 다시 보여줌',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: T.muted)),
                    ]),
                  ),
                  SizedBox(width: 8),
                  Pill('지금 보기', onTap: () async {
                    await widget.tasks.unsnooze(u.task);
                    _load();
                  }),
                ]),
              ),
            ),
            if (u != d.snoozed.last) Hair(),
          ],
        ],
      );
}
