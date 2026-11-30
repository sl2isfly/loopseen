import 'package:flutter/material.dart';

import '../data/capture.dart';
import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../logic/embedding_service.dart';
import '../logic/query_expander.dart';
import '../logic/task_search.dart';
import '../logic/task_service.dart';
import 'format.dart';
import 'task_detail_screen.dart';

/// 기억 검색: 흐릿한 말로 쳐도 뜻이 가까운 제목을 찾고, 작업 단위로 묶어 보여줌.
/// 작업 카드를 펼치면 검색어와 맞은 항목이 먼저, 같은 작업의 나머지가 아래에.
class SearchScreen extends StatefulWidget {
  final CaptureRepository repo;
  final EmbeddingService embed;
  final TaskService tasks;
  const SearchScreen({super.key, required this.repo, required this.embed, required this.tasks});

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
      appBar: AppBar(
        title: TextField(
          controller: _ctl,
          autofocus: ready,
          enabled: ready,
          decoration: InputDecoration(
            hintText: ready ? '어디서 봤더라… (예: 비싼 자전거 영상)' : '설정에서 검색 모델을 먼저 받아 주세요',
            border: InputBorder.none,
          ),
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(typed: true),
        ),
      ),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_ms != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                  '${_groups.isEmpty ? '찾은 게 없어요' : '맞는 작업 ${_strong.length}개'}${_terms.isEmpty ? '' : '\n함께 찾은 말: ${_terms.join(', ')}'}',
                  style: Theme.of(context).textTheme.bodySmall),
            ),
          Expanded(
            child: ListView(
              children: [
                for (final g in _strong) ...[_card(g), const Divider(height: 1)],
                // 점수가 낮은 꼬리는 접어 둠 ("json" 검색에 김치찌개·송어가 같이 나오던 것, 11-02 검증)
                if (_weak.isNotEmpty)
                  ExpansionTile(
                    title: Text('관련 낮은 결과 ${_weak.length}개', style: Theme.of(context).textTheme.bodyMedium),
                    children: [for (final g in _weak) _card(g)],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(TaskHits<TaskGroup> g) {
    final t = g.task;
    if (t == null) {
      // 작업에 안 묶인 제목 (최근 14일 밖 등)
      final h = g.hits.first;
      final c = _rows[h.id];
      return ListTile(
        title: Text(h.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: c == null ? null : Text(sourceLine(c.pkg, c.author, c.domain), maxLines: 1, overflow: TextOverflow.ellipsis),
        // 작업이 없으니 원래 앱으로 바로 (상세와 같은 열기)
        trailing: c == null ? null : const Icon(Icons.open_in_new, size: 20),
        onTap: c == null ? null : () => _openSource(c, h.title),
      );
    }
    // 맨 위는 검색어와 맞은 제목 하나, 그 아래는 어디서 본 것인지(앱 · 작성자/사이트).
    // 전엔 작업 이름 + "맞은 것: 제목 · 제목 · 제목"이라 긴 캡션이 겹쳐 헷갈렸음 (11-30)
    final h = g.hits.first;
    final item = t.items.where((i) => i.ids.contains(h.id)).firstOrNull ?? t.latest;
    final n = t.items.length;
    final lines = [
      sourceLine(item.pkg, item.author, item.domain),
      // 여러 개가 묶인 작업이면 그 작업 이름도 (누르면 그 작업 상세로 감)
      if (n > 1) t.label == item.title ? '같은 작업에 ${n - 1}개 더' : '작업 ‘${clip(t.label, 18)}’ · 제목 $n개',
    ];
    return ListTile(
      title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(lines.join('\n'), maxLines: 2, overflow: TextOverflow.ellipsis),
      isThreeLine: lines.length > 1,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _openTask(t),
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
