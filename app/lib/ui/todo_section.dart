import 'package:flutter/material.dart';

import '../data/todo_repository.dart';
import 'format.dart';
import 'home_parts.dart';
import 'parts.dart';
import 'tokens.dart';

/// 홈의 "말해 놓은 일": 카톡에서 내가 "해야 되는데"라고 말한 것. 밀면 치우기, 체크 버튼은 했음(둘 다 홈에서 되돌리기 가능),
/// 줄을 누르면 상세(onOpen), 머리의 "전체 할 일"은 onAll.
class TodoSection extends StatelessWidget {
  final List<Todo> items;
  final ValueChanged<int> onDone;
  final ValueChanged<int> onDismiss;
  final ValueChanged<int>? onOpen;
  final VoidCallback? onAll;
  final DateTime? now;
  const TodoSection({
    super.key,
    required this.items,
    required this.onDone,
    required this.onDismiss,
    this.onOpen,
    this.onAll,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    final at = now ?? DateTime.now();
    return Section(
      title: '말해 놓은 일',
      count: items.isEmpty ? null : '${items.length}',
      trailing: onAll == null
          ? null
          : TextButton(
              onPressed: onAll,
              style: TextButton.styleFrom(foregroundColor: T.muted, minimumSize: const Size(0, 40)),
              child: const Text('전체 할 일', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
      children: [
        if (items.isEmpty)
          const EmptyNote('남은 할 일 없음', '카톡에서 "~해야 돼"라고 말하면 여기에 떠요. 끝낸 것·치운 것은 전체 할 일에 있어요.')
        else
          SoftCard(
            radius: 22,
            child: Column(children: [
              for (final t in items) ...[
                Dismissible(
                  key: ValueKey('todo-${t.id}'),
                  onDismissed: (_) => onDismiss(t.id),
                  background: Container(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.only(left: 20),
                    color: T.secondary,
                    child: Icon(Icons.close, size: 18, color: T.muted),
                  ),
                  secondaryBackground: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    color: T.secondary,
                    child: Icon(Icons.close, size: 18, color: T.muted),
                  ),
                  child: Material(
                    color: T.raised,
                    // 줄 전체 누르기 = 했음이었는데 스크롤하다 잘못 눌러 사라짐(11-23) → 했음은 체크 버튼, 줄은 상세
                    child: InkWell(
                      onTap: onOpen == null ? null : () => onOpen!(t.id),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 10, 16, 10),
                        child: Row(children: [
                          IconButton(
                            onPressed: () => onDone(t.id),
                            tooltip: '했음',
                            icon: Icon(Icons.radio_button_unchecked, size: 26, color: T.faint),
                            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                            padding: EdgeInsets.zero,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(t.shown,
                                  style: TextStyle(
                                      fontSize: 16, height: 1.3, fontWeight: FontWeight.w600, color: T.text, letterSpacing: -0.4),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 3),
                              Text(
                                [
                                  if (t.state == 'new') '새로 잡힘',
                                  ?t.from,
                                  friendlyTime(DateTime.fromMillisecondsSinceEpoch(t.ts), at),
                                  // 방 이름은 길 수 있어서 맨 뒤 (잘려도 앱·시각은 남게). 전체는 상세에서
                                  if (t.who != null && t.who!.isNotEmpty) t.who!,
                                ].join(' · '),
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: T.muted),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
                if (t != items.last) Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: const Hair()),
              ],
            ]),
          ),
      ],
    );
  }
}
