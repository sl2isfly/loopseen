import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/data/capture_repository.dart';
import 'package:loopseen/ui/settings_screen.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

// 실제 SQLCipher는 PC에서 못 돌려서 실행된 SQL만 기록하는 가짜 DB로 확인
class _FakeDb implements Database {
  final sql = <String>[];
  final deleted = <String>[];
  final queries = <(String, List<Object?>?)>[];
  @override
  Future<List<Map<String, Object?>>> rawQuery(String s, [List<Object?>? a]) async {
    queries.add((s, a));
    return [
      {'COUNT(*)': 3}
    ];
  }

  @override
  Future<void> execute(String s, [List<Object?>? a]) async => sql.add(s);
  @override
  Future<int> delete(String table, {String? where, List<Object?>? whereArgs}) async {
    deleted.add(where == null ? table : '$table WHERE $where');
    return 0;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('deleteAllClearsTodos', () async {
    final db = _FakeDb();
    final repo = CaptureRepository()..attach(db);
    await repo.deleteAll();
    expect(db.deleted, containsAll(['todos', 'vectors'])); // vectors 전체 삭제라 task='todo' 벡터 포함
    expect(db.deleted, isNot(contains('vectors WHERE task <> \'todo\'')));
  });

  test('deleteSinceClearsTodosAndTodoVectors', () async {
    final db = _FakeDb();
    final repo = CaptureRepository()..attach(db);
    await repo.deleteSince(DateTime(2026, 11, 1));
    expect(db.deleted, contains('todos WHERE ts >= ?'));
    expect(db.sql.any((s) => s.contains("task = 'todo'") && s.contains('FROM todos')), isTrue);
    expect(db.sql.any((s) => s.contains("task <> 'todo'") && s.contains('FROM captures')), isTrue);
  });

  test('todos DDL matches spec', () {
    expect(CaptureRepository.todosCreateSql, contains("state TEXT NOT NULL DEFAULT 'new'"));
    expect(CaptureRepository.todosIndexSql, contains('todos_ts'));
  });

  // 최종 리뷰 I3: 지우기 줄이 할 일 개수도 셈 (todos.ts도 captures처럼 ms)
  test('todoCountSince counts todos in window', () async {
    final db = _FakeDb();
    final repo = CaptureRepository()..attach(db);
    final since = DateTime(2026, 11, 1);
    expect(await repo.todoCountSince(since), 3);
    expect(db.queries.single.$1, 'SELECT COUNT(*) FROM todos WHERE ts >= ?');
    expect(db.queries.single.$2, [since.millisecondsSinceEpoch]);
  });

  test('delete count text', () {
    expect(deleteCountText(5, 0), '기록 5개');
    expect(deleteCountText(0, 2), '기록 0개 · 말해 놓은 일 2개');
    expect(deleteCountText(5, 2), '기록 5개 · 말해 놓은 일 2개');
  });

  test('쓴 횟수 한 줄', () {
    expect(useSummary({}), isNull);
    expect(useSummary({'search': 3, 'search_open': 2, 'open': 4}), '검색 3번(결과 연 것 2) · 열기 4 · 나중에 0 · 치우기 0 · 할 일 했음 0');
  });
}
