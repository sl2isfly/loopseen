import 'package:flutter/material.dart';

import '../data/supported_apps.dart';
import '../logic/task_service.dart';
import 'task_detail_screen.dart';

/// 전체 작업 목록: 묶기 결과 전부, 누르면 작업 상세
class TaskScreen extends StatefulWidget {
  final TaskService tasks;
  const TaskScreen({super.key, required this.tasks});

  @override
  State<TaskScreen> createState() => _TaskScreenState();
}

class _TaskScreenState extends State<TaskScreen> {
  List<TaskGroup>? _groups;
  String? _error;
  int? _ms;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _groups = null);
    final sw = Stopwatch()..start();
    try {
      final g = await widget.tasks.load(force: true);
      if (mounted) {
        setState(() {
          _groups = g;
          _ms = sw.elapsedMilliseconds;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = _groups;
    final multi = g?.where((t) => t.items.length > 1).length ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(g == null ? '작업 묶는 중…' : '작업 $multi개 · 따로 ${g.length - multi}개'),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _error != null
          ? Center(child: Text('오류: $_error'))
          : g == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text('최근 14일, 서로 다른 제목 ${g.fold(0, (n, t) => n + t.items.length)}개 · ${_ms}ms',
                          style: Theme.of(context).textTheme.bodySmall),
                    ),
                    for (final t in g) _tile(t),
                  ],
                ),
    );
  }

  Widget _tile(TaskGroup t) {
    final apps = t.apps.map(appName).join(', ');
    return ListTile(
      title: Text(t.label, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text('${t.items.length}개 · $apps · ${_ago(t.last)}'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(t),
    );
  }

  // 누르면 작업 상세(검색 화면과 같은 길). 상세에서 나중에·치우기를 했을 수 있어 돌아오면 다시 묶음
  Future<void> _open(TaskGroup t) async {
    final u = await widget.tasks.detailOf(t);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TaskDetailScreen(task: u, tasks: widget.tasks)));
    if (mounted) _load();
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return '${d.inMinutes}분 전';
    if (d.inDays < 1) return '${d.inHours}시간 전';
    return '${d.inDays}일 전';
  }
}
