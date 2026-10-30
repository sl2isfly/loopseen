import 'package:flutter/material.dart';

import '../data/capture.dart';
import '../data/capture_repository.dart';
import '../data/supported_apps.dart';
import '../logic/embedding_service.dart';
import '../logic/task_search.dart';
import '../logic/task_service.dart';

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
              child: Text('작업 ${_groups.length}개 · ${_ms}ms', style: Theme.of(context).textTheme.bodySmall),
            ),
          Expanded(
            child: ListView.separated(
              itemCount: _groups.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) => _card(_groups[i]),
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
          '유사도 ${h.score.toStringAsFixed(2)}',
        ].join(' · ')),
      );
    }
    final matched = {for (final h in g.hits) h.title};
    final rest = t.items.where((i) => !matched.contains(i.title)).toList().reversed;
    final apps = t.apps.map(appName).join(', ');
    return ExpansionTile(
      title: Text(t.label, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text('${t.items.length}개 중 ${g.hits.length}개 일치 · $apps · 유사도 ${g.best.toStringAsFixed(2)}'),
      children: [
        for (final h in g.hits)
          ListTile(
            dense: true,
            leading: const Icon(Icons.search, size: 18),
            title: Text(h.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('유사도 ${h.score.toStringAsFixed(2)}'),
          ),
        for (final i in rest)
          ListTile(
            dense: true,
            title: Text(i.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text([appName(i.pkg), if (i.author != null) i.author!].join(' · ')),
          ),
      ],
    );
  }
}
