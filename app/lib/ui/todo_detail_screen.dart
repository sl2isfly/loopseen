import 'package:flutter/material.dart';

import '../data/todo_repository.dart';
import 'format.dart';
import 'parts.dart';
import 'tokens.dart';

/// 열린 할 일이면 new·seen
bool todoOpen(Todo t) => t.state == 'new' || t.state == 'seen';

String todoStateWord(String s) => switch (s) {
      'done' => '했음',
      'dismissed' => '치움',
      'new' => '새로 잡힘',
      _ => '남은 일',
    };

/// 할 일 상세. 고른 행동(done·dismissed·seen)을 돌려주고 닫힘 → 바꾸기·되돌리기는 부른 화면이 함.
class TodoDetailScreen extends StatelessWidget {
  final Todo todo;
  final String? taskLabel; // 연결된 작업 이름
  final VoidCallback? onOpenTask;
  final DateTime? now;
  const TodoDetailScreen({super.key, required this.todo, this.taskLabel, this.onOpenTask, this.now});

  @override
  Widget build(BuildContext context) {
    final t = todo;
    final at = now ?? DateTime.now();
    final open = todoOpen(t);
    final polished = t.polished != null && t.polished != t.phrase;
    void pick(String s) => Navigator.of(context).pop(s);
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: const Text('말해 놓은 일')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(T.pad, 4, T.pad, 32),
        children: [
          Semantics(header: true, child: Text(t.shown, style: T.title)),
          const SizedBox(height: 6),
          Text([todoStateWord(t.state), when(DateTime.fromMillisecondsSinceEpoch(t.ts), at)].join(' · '),
              style: T.meta.copyWith(fontSize: 14)),
          if (polished) ...[
            const SizedBox(height: 4),
            Text('처음 잡힌 말: ${t.phrase}', style: T.meta),
          ],
          const SizedBox(height: 20),
          if (taskLabel != null && onOpenTask != null) ...[
            Panel(
              title: '관련 작업',
              children: [
                RowCard(
                  onTap: onOpenTask,
                  child: Row(children: [
                    Expanded(child: Text(taskLabel!, style: T.body, maxLines: 2, overflow: TextOverflow.ellipsis)),
                    Icon(Icons.chevron_right, color: T.muted),
                  ]),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
          if (open) ...[
            SizedBox(
              width: double.infinity,
              child: PrimaryButton('했음', icon: Icons.check, onPressed: () => pick('done')),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => pick('dismissed'),
                style: OutlinedButton.styleFrom(foregroundColor: T.text, minimumSize: const Size.fromHeight(48)),
                child: const Text('치우기 (할 일 아님)'),
              ),
            ),
          ] else
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => pick('seen'),
                icon: const Icon(Icons.undo, size: 18),
                style: OutlinedButton.styleFrom(foregroundColor: T.text, minimumSize: const Size.fromHeight(48)),
                label: const Text('다시 남은 일로'),
              ),
            ),
        ],
      ),
    );
  }
}
