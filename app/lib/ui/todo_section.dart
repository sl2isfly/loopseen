import 'package:flutter/material.dart';

import '../data/todo_repository.dart';
import 'format.dart';
import 'parts.dart';
import 'tokens.dart';

/// 홈의 "말해 놓은 일": 카톡에서 내가 "해야 되는데"라고 말한 것. 밀면 치우기, 누르면 했음.
/// 액센트 색은 '멈춘 자리' 전용이라 안 씀.
class TodoSection extends StatelessWidget {
  final List<Todo> items;
  final Map<int, String> links; // todo id → 작업 이름(연결된 것만)
  final ValueChanged<int> onDone;
  final ValueChanged<int> onDismiss;
  final ValueChanged<int> onOpenTask;
  final DateTime? now;
  const TodoSection({
    super.key,
    required this.items,
    this.links = const {},
    required this.onDone,
    required this.onDismiss,
    required this.onOpenTask,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final at = now ?? DateTime.now();
    return Panel(
      title: '말해 놓은 일',
      count: '${items.length}',
      children: [
        for (final t in items) ...[
          Dismissible(
            key: ValueKey('todo-${t.id}'),
            onDismissed: (_) => onDismiss(t.id),
            background: Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.only(left: 16),
              decoration: BoxDecoration(color: T.secondary, borderRadius: BorderRadius.circular(T.radiusRow)),
              child: Icon(Icons.close, size: 18, color: T.muted),
            ),
            secondaryBackground: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 16),
              decoration: BoxDecoration(color: T.secondary, borderRadius: BorderRadius.circular(T.radiusRow)),
              child: Icon(Icons.close, size: 18, color: T.muted),
            ),
            child: RowCard(
              onTap: () => onDone(t.id),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: T.rowHeight - 20),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.shown, style: T.body, maxLines: 2, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (t.state == 'new') '새로 잡힘',
                            when(DateTime.fromMillisecondsSinceEpoch(t.ts), at),
                          ].join(' · '),
                          style: T.meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (links.containsKey(t.id))
                    TextButton(
                      onPressed: () => onOpenTask(t.id),
                      style: TextButton.styleFrom(foregroundColor: T.text, minimumSize: const Size(48, 44)),
                      child: const Text('작업 보기', style: TextStyle(fontWeight: FontWeight.w600)),
                    )
                  else
                    const SizedBox(width: 8),
                ]),
              ),
            ),
          ),
          if (t != items.last) const SizedBox(height: 8),
        ],
      ],
    );
  }
}
