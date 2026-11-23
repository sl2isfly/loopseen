import 'package:flutter/material.dart';

import '../data/todo_repository.dart';
import 'format.dart';
import 'parts.dart';
import 'tokens.dart';

/// 홈의 "말해 놓은 일": 카톡에서 내가 "해야 되는데"라고 말한 것. 밀면 치우기, 체크 버튼은 했음(둘 다 홈에서 되돌리기 가능),
/// 줄을 누르면 상세(onOpen), 머리의 "전체 할 일"은 onAll.
/// 액센트 색은 '멈춘 자리' 전용이라 안 씀.
class TodoSection extends StatelessWidget {
  final List<Todo> items;
  final Map<int, String> links; // todo id → 작업 이름(연결된 것만)
  final ValueChanged<int> onDone;
  final ValueChanged<int> onDismiss;
  final ValueChanged<int> onOpenTask;
  final ValueChanged<int>? onOpen;
  final VoidCallback? onAll;
  final DateTime? now;
  const TodoSection({
    super.key,
    required this.items,
    this.links = const {},
    required this.onDone,
    required this.onDismiss,
    required this.onOpenTask,
    this.onOpen,
    this.onAll,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    final at = now ?? DateTime.now();
    return Panel(
      title: '말해 놓은 일',
      count: items.isEmpty ? null : '${items.length}',
      trailing: onAll == null
          ? null
          : TextButton(
              onPressed: onAll,
              style: TextButton.styleFrom(foregroundColor: T.text, minimumSize: const Size(0, 32)),
              child: const Text('전체 할 일'),
            ),
      children: [
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              border: Border.all(color: T.control),
              borderRadius: BorderRadius.circular(T.radiusRow),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('남은 할 일 없음', style: T.body),
              const SizedBox(height: 4),
              Text('카톡에서 "~해야 돼"라고 말하면 여기에 떠요. 끝낸 것·치운 것은 전체 할 일에 있어요.', style: T.meta),
            ]),
          ),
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
              padding: const EdgeInsets.fromLTRB(4, 10, 6, 10),
              // 줄 전체 누르기 = 했음이었는데 스크롤하다 잘못 눌러 사라짐(11-23) → 했음은 체크 버튼, 줄은 상세
              onTap: onOpen == null ? null : () => onOpen!(t.id),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: T.rowHeight - 20),
                child: Row(children: [
                  IconButton(
                    onPressed: () => onDone(t.id),
                    tooltip: '했음',
                    icon: Icon(Icons.radio_button_unchecked, color: T.muted),
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    padding: EdgeInsets.zero,
                  ),
                  const SizedBox(width: 4),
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
