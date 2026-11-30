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

Widget _info(Widget lead, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        SizedBox(width: 28, child: Center(child: lead)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text,
              style: TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w600, color: T.text, letterSpacing: -0.3),
              maxLines: 2,
              overflow: TextOverflow.ellipsis),
        ),
      ]),
    );

/// 할 일 상세. 고른 행동(done·dismissed·seen)을 돌려주고 닫힘 → 바꾸기·되돌리기는 부른 화면이 함.
class TodoDetailScreen extends StatelessWidget {
  final Todo todo;
  final DateTime? now;
  const TodoDetailScreen({super.key, required this.todo, this.now});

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
          // 일 / 어디서·언제 / 누구와의 대화(채팅방) 순서. 홈 줄에선 방 이름이 길면 잘려서 여기서 다 보여 줌
          Semantics(header: true, child: Text(t.shown, style: T.title)),
          if (polished) ...[
            const SizedBox(height: 4),
            Text('처음 잡힌 말: ${t.phrase}', style: T.meta),
          ],
          const SizedBox(height: 16),
          SoftCard(
            radius: 20,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(children: [
                _info(
                  t.src == null ? Icon(Icons.schedule, size: 20, color: T.muted) : AppBadge(t.src!, size: 28),
                  [?t.from, friendlyTime(DateTime.fromMillisecondsSinceEpoch(t.ts), at), if (!open || t.state == 'new') todoStateWord(t.state)]
                      .join(' · '),
                ),
                if (t.who != null && t.who!.isNotEmpty) ...[
                  Divider(height: 1, thickness: 1, color: T.border),
                  // 방 이름만 한 줄로 (아이콘·라벨 없이). 길면 둘째 줄까지
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(t.who!,
                          style: TextStyle(
                              fontSize: 15, height: 1.4, fontWeight: FontWeight.w600, color: T.text, letterSpacing: -0.3),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 20),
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
