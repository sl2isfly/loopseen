import 'dart:typed_data';

import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../data/todo_repository.dart';
import 'embedding_service.dart';
import 'task_service.dart';
import 'todo_linker.dart';
import 'todo_polisher.dart';
import 'vectors.dart';

/// 홈에 보여줄 "말해 놓은 일" 묶음
class TodoView {
  final List<Todo> items;
  final Map<int, TaskGroup> links; // todo id → 이어진 작업
  const TodoView(this.items, this.links);
  static const empty = TodoView([], {});
}

/// "말해 놓은 일" 홈용 글루: 토글 확인 → 문구 다듬기 → 벡터 채우기 → 작업 잇기. 전부 기기 안(다듬기만 선택 기능).
class TodoService {
  final CaptureRepository captures;
  final EmbeddingService embed;
  final TodoRepository repo;
  final TodoPolisher polisher;
  TodoService(this.captures, this.embed)
      : repo = TodoRepository(captures.database),
        polisher = TodoPolisher(TodoRepository(captures.database), RelayPolishSource(), captures);

  /// 토글이 꺼져 있으면 아무것도 안 읽음. [foreground]일 때만 임베딩 계산(뒤에서는 안 돌림)
  Future<TodoView> load(List<TaskGroup> groups, {required bool foreground}) async {
    if (!await NativeBridge.kakaoTodo() && !await NativeBridge.igTodo()) return TodoView.empty;
    await polisher.polishNew();
    final items = await repo.active();
    if (items.isEmpty) return TodoView.empty;
    if (!foreground || !embed.ready) return TodoView(items, const {});
    try {
      final saved = await repo.todoVectors();
      for (final t in items) {
        if (saved.containsKey(t.id)) continue;
        final v = encodeVec(await embed.embedQuery(t.shown));
        await repo.putTodoVector(t.id, v);
        saved[t.id] = v;
      }
      final todoVecs = {for (final t in items) t.id: decodeVec(saved[t.id]!)};
      final taskVecs = <String, List<Float32List>>{
        for (final (i, g) in groups.indexed) '$i': [for (final it in g.items) Float32List.fromList(it.vec)],
      };
      final linked = TodoLinker.link(todoVecs, taskVecs, await embed.meanVec());
      return TodoView(items, {for (final e in linked.entries) e.key: groups[int.parse(e.value)]});
    } catch (_) {
      return TodoView(items, const {}); // 계산이 안 돼도 목록은 보여줌
    }
  }
}
