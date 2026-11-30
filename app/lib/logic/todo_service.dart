import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../data/todo_repository.dart';
import 'todo_polisher.dart';

/// "말해 놓은 일" 홈용 글루: 토글 확인 → 문구 다듬기(선택 기능) → 남은 할 일.
/// 11-30: 할 일을 뜻이 비슷한 작업에 자동으로 잇던 것은 뺌 — 주제어 없는 문구("마저 수정할 것 검토하기")나
/// 폰 기록에 짝이 없는 할 일(PC에서 할 일)이 엉뚱한 작업·인스타 게시물에 붙었음. 필요하면 사용자가 검색해서 찾음
class TodoService {
  final TodoRepository repo;
  final TodoPolisher polisher;
  TodoService(CaptureRepository captures)
      : repo = TodoRepository(captures.database),
        polisher = TodoPolisher(TodoRepository(captures.database), RelayPolishSource(), captures);

  /// 토글이 꺼져 있으면 아무것도 안 읽음
  Future<List<Todo>> load() async {
    if (!await NativeBridge.kakaoTodo() && !await NativeBridge.igTodo()) return const [];
    await polisher.polishNew();
    return repo.active();
  }
}
