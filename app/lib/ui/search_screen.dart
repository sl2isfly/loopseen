import 'package:flutter/material.dart';

import '../data/capture.dart';
import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../logic/embedding_service.dart';
import '../logic/query_expander.dart';
import '../logic/task_search.dart';
import '../logic/task_service.dart';
import 'format.dart';
import 'parts.dart';
import 'task_detail_screen.dart';
import 'tokens.dart';

/// 기억 검색: 흐릿한 말로 쳐도 뜻이 가까운 제목을 찾고, 작업 단위로 묶어 보여줌.
/// 작업 카드를 펼치면 검색어와 맞은 항목이 먼저, 같은 작업의 나머지가 아래에.
class SearchScreen extends StatefulWidget {
  final CaptureRepository repo;
  final EmbeddingService embed;
  final TaskService tasks;
  final bool autofocus; // 들어오자마자 키보드를 올릴지
  const SearchScreen({super.key, required this.repo, required this.embed, required this.tasks, this.autofocus = true});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctl = TextEditingController();
  List<TaskHits<TaskGroup>> _groups = [];
  final Map<int, Capture?> _rows = {}; // 작업 밖 결과의 앱·작성자 표시용
  bool _busy = false;
  int? _ms;
  late final _expander = QueryExpander(widget.repo);
  List<String> _terms = []; // 서버가 넓혀 준 말 (토글 켰을 때만)
  int _seq = 0; // 새로 검색하면 늦게 온 결과는 버림
  bool _showWeak = false;

  @override
  void dispose() {
    _ctl.dispose();
    widget.embed.releaseSearch();
    super.dispose();
  }

  /// [typed]: 사용자가 검색어를 쳐서 찾은 것 (상세에서 돌아와 다시 찾는 건 횟수에 안 셈)
  Future<void> _search({bool typed = false}) async {
    // 개발용: "/eval" → 검색 방식별 적중률 (adb로 한글 입력이 안 돼서 영문 명령)
    if (_ctl.text.trim() == '/eval') {
      setState(() => _busy = true);
      final report = await widget.embed.evaluate();
      if (mounted) {
        setState(() => _busy = false);
        showDialog(context: context, builder: (_) => AlertDialog(title: const Text('검색 평가'), content: SingleChildScrollView(child: Text(report))));
      }
      return;
    }
    final query = _ctl.text;
    if (typed && query.trim().isNotEmpty) widget.repo.logUse(Use.search);
    final seq = ++_seq;
    setState(() {
      _busy = true;
      _terms = [];
      _showWeak = false;
    });
    final sw = Stopwatch()..start();
    try {
      // 폰 안 결과를 먼저 보여주고, 넓힌 말이 오면 합쳐서 다시
      final first = await _find(query);
      if (!mounted || seq != _seq) return;
      setState(() {
        _groups = first;
        _ms = sw.elapsedMilliseconds;
      });
      final terms = await _expander.expand(query);
      if (terms.isEmpty || !mounted || seq != _seq) return;
      final wide = await _find(query, terms);
      if (!mounted || seq != _seq) return;
      setState(() {
        _groups = wide;
        _terms = terms;
      });
    } catch (e) {
      if (mounted && seq == _seq) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('검색 오류: $e')));
    } finally {
      if (mounted && seq == _seq) {
        setState(() {
          _ms = sw.elapsedMilliseconds;
          _busy = false;
        });
      }
    }
  }

  Future<List<TaskHits<TaskGroup>>> _find(String query, [List<String> terms = const []]) async {
    final hits = await widget.embed.search(query, terms: terms);
    await widget.tasks.load();
    final groups = groupHitsByTask<TaskGroup>(hits, widget.tasks.taskOf);
    for (final g in groups.where((g) => g.task == null)) {
      _rows[g.hits.first.id] = await widget.repo.byId(g.hits.first.id);
    }
    return groups;
  }

  // 글자가 맞은 결과가 하나라도 있으면 뜻만 비슷한 것은 접음("엔트로픽"에 관계없는 쇼츠가 뜨던 것, 11-25). 없으면
  // 1등의 60%보다 낮거나 0.1 미만이면 관련 낮음 (첫 결과는 항상 보임)
  static const _relative = 0.6, _floor = 0.1;
  bool _isStrong(TaskHits<TaskGroup> g) =>
      _groups.first.literal > 0
          ? g.literal > 0
          : identical(g, _groups.first) || (g.best >= _groups.first.best * _relative && g.best >= _floor);
  List<TaskHits<TaskGroup>> get _strong => [for (final g in _groups) if (_isStrong(g)) g];
  List<TaskHits<TaskGroup>> get _weak => [for (final g in _groups) if (!_isStrong(g)) g];

  @override
  Widget build(BuildContext context) {
    final ready = widget.embed.ready;
    return Scaffold(
      appBar: AppBar(titleSpacing: T.pad, title: const Text('검색')),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(T.pad, 4, T.pad, 0),
            child: Material(
              color: T.raised,
              shape: StadiumBorder(side: BorderSide(color: T.border)),
              clipBehavior: Clip.antiAlias,
              child: Row(children: [
                const SizedBox(width: 18),
                Icon(Icons.search, size: 21, color: T.text),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _ctl,
                    autofocus: ready && widget.autofocus,
                    enabled: ready,
                    style: TextStyle(fontSize: 16, color: T.text),
                    cursorColor: T.text,
                    decoration: InputDecoration(
                      hintText: ready ? '어디서 봤더라… 기억나는 대로' : '검색 모델이 아직 없어요',
                      hintStyle: TextStyle(fontSize: 16, color: T.muted),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(typed: true),
                  ),
                ),
                ValueListenableBuilder(
                  valueListenable: _ctl,
                  builder: (_, v, _) => v.text.isEmpty
                      ? const SizedBox(width: 14)
                      : IconButton(
                          tooltip: '지우기',
                          icon: Icon(Icons.close, size: 20, color: T.muted),
                          onPressed: _ctl.clear,
                        ),
                ),
              ]),
            ),
          ),
          SizedBox(
            height: 2,
            child: _busy
                ? LinearProgressIndicator(minHeight: 2, color: T.text, backgroundColor: Colors.transparent)
                : null,
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(T.pad, 12, T.pad, 24),
              children: [
                if (!ready)
                  Text('설정에서 검색 모델을 먼저 받아 주세요. 한 번만 받으면 이 폰 안에서만 돌아요.', style: T.meta.copyWith(fontSize: 14))
                else if (_ms == null) ...[
                  Text('제목이 기억 안 나도 돼요', style: T.body.copyWith(fontSize: 16)),
                  const SizedBox(height: 4),
                  Text('본 내용을 기억나는 대로 써 보세요. 오타가 있어도, 낱말이 달라도 뜻이 가까우면 찾아요.',
                      style: T.meta.copyWith(fontSize: 14)),
                ] else ...[
                  Text(_groups.isEmpty ? '찾은 게 없어요' : '맞는 것 ${_strong.length}개', style: T.section.copyWith(fontSize: 16)),
                  if (_terms.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text('함께 찾은 말: ${_terms.join(', ')}', style: T.meta),
                  ],
                  const SizedBox(height: 10),
                  for (final g in _strong) ...[_card(g), const SizedBox(height: 8)],
                  // 점수가 낮은 꼬리는 접어 둠 ("json" 검색에 김치찌개·송어가 같이 나오던 것, 11-02 검증)
                  if (_weak.isNotEmpty) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => setState(() => _showWeak = !_showWeak),
                        style: TextButton.styleFrom(foregroundColor: T.muted, minimumSize: const Size(0, 44)),
                        child: Text(_showWeak ? '관련 낮은 결과 접기' : '관련 낮은 결과 ${_weak.length}개 보기'),
                      ),
                    ),
                    if (_showWeak)
                      for (final g in _weak) ...[_card(g), const SizedBox(height: 8)],
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 카드 하나: 맨 위는 검색어와 맞은 제목, 그 아래는 어디서 본 것인지(앱 · 작성자/사이트).
  // 전엔 작업 이름 + "맞은 것: 제목 · 제목 · 제목"이라 긴 캡션이 겹쳐 헷갈렸음 (11-30)
  Widget _card(TaskHits<TaskGroup> g) {
    final t = g.task;
    final h = g.hits.first;
    final String title;
    final List<String> lines;
    final VoidCallback? onTap;
    final IconData icon;
    if (t == null) {
      // 작업에 안 묶인 제목 (최근 14일 밖 등): 작업이 없으니 원래 앱으로 바로
      final c = _rows[h.id];
      title = h.title;
      lines = [if (c != null) sourceLine(c.pkg, c.author, c.domain)];
      onTap = c == null ? null : () => _openSource(c, h.title);
      icon = Icons.open_in_new;
    } else {
      final item = t.items.where((i) => i.ids.contains(h.id)).firstOrNull ?? t.latest;
      final n = t.items.length;
      title = item.title;
      lines = [
        sourceLine(item.pkg, item.author, item.domain),
        // 여러 개가 묶인 작업이면 그 작업 이름도 (누르면 그 작업 상세로 감)
        if (n > 1) t.label == item.title ? '같은 작업에 ${n - 1}개 더' : '작업 ‘${clip(t.label, 18)}’ · 제목 $n개',
      ];
      onTap = () => _openTask(t);
      icon = Icons.chevron_right;
    }
    return RowCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: T.body.copyWith(fontSize: 15), maxLines: 2, overflow: TextOverflow.ellipsis),
            for (final l in lines) ...[
              const SizedBox(height: 2),
              Text(l, style: T.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ]),
        ),
        const SizedBox(width: 6),
        Icon(icon, size: 20, color: T.muted),
      ]),
    );
  }

  Future<void> _openSource(Capture c, String title) async {
    final ok = await NativeBridge.openSource(pkg: c.pkg, title: title, author: c.author, domain: c.domain, url: c.url);
    if (ok) widget.repo.logUse(Use.searchOpen);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('원래 앱을 열지 못했어요')));
    }
  }

  Future<void> _openTask(TaskGroup t) async {
    widget.repo.logUse(Use.searchOpen);
    final u = await widget.tasks.detailOf(t);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TaskDetailScreen(task: u, tasks: widget.tasks)));
    // 상세에서 나중에·치우기를 했을 수 있으니 다시 찾음
    if (mounted && _ctl.text.trim().isNotEmpty) _search();
  }
}
