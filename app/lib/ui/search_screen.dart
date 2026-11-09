import 'package:flutter/material.dart';

import '../data/capture.dart';
import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../data/supported_apps.dart';
import '../logic/embedding_service.dart';
import '../logic/task_search.dart';
import '../logic/task_service.dart';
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

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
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
    setState(() => _busy = true);
    final sw = Stopwatch()..start();
    try {
      final hits = await widget.embed.search(_ctl.text);
      await widget.tasks.load();
      final groups = groupHitsByTask<TaskGroup>(hits, widget.tasks.taskOf);
      for (final g in groups.where((g) => g.task == null)) {
        _rows[g.hits.first.id] = await widget.repo.byId(g.hits.first.id);
      }
      if (mounted) setState(() => _groups = groups);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('검색 오류: $e')));
    } finally {
      if (mounted) {
        setState(() {
          _ms = sw.elapsedMilliseconds;
          _busy = false;
        });
      }
    }
  }

  // 1등의 60%보다 낮거나 0.1 미만이면 관련 낮음 (첫 결과는 항상 보임)
  static const _relative = 0.6, _floor = 0.1;
  bool _isStrong(TaskHits<TaskGroup> g) =>
      identical(g, _groups.first) || (g.best >= _groups.first.best * _relative && g.best >= _floor);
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
          onSubmitted: (_) => _search(),
        ),
      ),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_ms != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                  _groups.isEmpty ? '찾은 게 없어요' : '맞는 작업 ${_strong.length}개',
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
        subtitle: Text([
          if (c != null) appName(c.pkg),
          if (c?.author != null) c!.author!,
          if (c?.domain != null) c!.domain!,
        ].join(' · ')),
        // 작업이 없으니 원래 앱으로 바로 (상세와 같은 열기)
        trailing: c == null ? null : const Icon(Icons.open_in_new, size: 20),
        onTap: c == null ? null : () => _openSource(c, h.title),
      );
    }
    final apps = t.apps.map(appName).join(', ');
    // 누르면 작업 상세(멈춘 자리 + 열기). 맞은 제목은 아래 줄에: 대표 이름과 단어가 달라도 왜 나왔는지 보이게
    return ListTile(
      title: Text(t.label, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '맞은 것: ${g.hits.take(3).map((h) => h.title).join(' · ')}\n'
        '$apps · 제목 ${t.items.length}개',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _openTask(t),
    );
  }

  Future<void> _openSource(Capture c, String title) async {
    final ok = await NativeBridge.openSource(pkg: c.pkg, title: title, author: c.author, domain: c.domain, url: c.url);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('원래 앱을 열지 못했어요')));
    }
  }

  Future<void> _openTask(TaskGroup t) async {
    final u = await widget.tasks.detailOf(t);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TaskDetailScreen(task: u, tasks: widget.tasks)));
    // 상세에서 나중에·치우기를 했을 수 있으니 다시 찾음
    if (mounted && _ctl.text.trim().isNotEmpty) _search();
  }
}
