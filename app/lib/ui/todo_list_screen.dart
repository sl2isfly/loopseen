import 'package:flutter/material.dart';

import '../data/todo_repository.dart';
import 'format.dart';
import 'parts.dart';
import 'todo_detail_screen.dart';
import 'tokens.dart';

/// 전체 할 일: 최근 14일, 남은 일 / 했음 / 치움. 누르면 상세.
class TodoListScreen extends StatefulWidget {
  final TodoRepository repo;
  final Map<int, String> links; // todo id → 작업 이름
  final Future<void> Function(int id)? onOpenTask;
  const TodoListScreen({super.key, required this.repo, this.links = const {}, this.onOpenTask});

  @override
  State<TodoListScreen> createState() => _TodoListScreenState();
}

class _TodoListScreenState extends State<TodoListScreen> {
  List<Todo>? _all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await widget.repo.recent();
    if (mounted) setState(() => _all = all);
  }

  Future<void> _open(Todo t) async {
    final link = widget.links[t.id];
    final open = widget.onOpenTask;
    final s = await Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (_) => TodoDetailScreen(
        todo: t,
        taskLabel: link,
        onOpenTask: link == null || open == null ? null : () => open(t.id),
      ),
    ));
    if (s == null || s == t.state) return;
    await widget.repo.setState(t.id, s);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(switch (s) { 'done' => '했음으로 표시했어요', 'dismissed' => '치웠어요', _ => '남은 일로 돌렸어요' }),
        action: SnackBarAction(
          label: '되돌리기',
          onPressed: () async {
            await widget.repo.setState(t.id, t.state);
            _load();
          },
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final now = DateTime.now();
    final groups = [
      ('남은 일', all?.where(todoOpen).toList() ?? []),
      ('했음', all?.where((t) => t.state == 'done').toList() ?? []),
      ('치움', all?.where((t) => t.state == 'dismissed').toList() ?? []),
    ];
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: const Text('전체 할 일')),
      body: all == null
          ? Center(child: CircularProgressIndicator(color: T.text))
          : ListView(
              padding: EdgeInsets.fromLTRB(T.pad, 4, T.pad, 32),
              children: [
                Text('최근 14일 동안 말해 놓은 일 ${all.length}개', style: T.meta.copyWith(fontSize: 14)),
                const SizedBox(height: 16),
                if (all.isEmpty) Text('아직 잡힌 할 일이 없어요.', style: T.meta),
                for (final (title, list) in groups)
                  if (list.isNotEmpty) ...[
                    Panel(
                      title: title,
                      count: '${list.length}',
                      children: [
                        for (final t in list) ...[
                          RowCard(
                            onTap: () => _open(t),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minHeight: T.rowHeight - 20),
                              child: Row(children: [
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t.shown,
                                        style: todoOpen(t)
                                            ? T.body
                                            : T.body.copyWith(color: T.muted, decoration: t.state == 'done' ? TextDecoration.lineThrough : null),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        [
                                          when(DateTime.fromMillisecondsSinceEpoch(t.ts), now),
                                          if (widget.links.containsKey(t.id)) widget.links[t.id]!,
                                        ].join(' · '),
                                        style: T.meta,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right, color: T.muted),
                              ]),
                            ),
                          ),
                          if (t != list.last) const SizedBox(height: 8),
                        ],
                      ],
                    ),
                    SizedBox(height: T.gap),
                  ],
              ],
            ),
    );
  }
}
