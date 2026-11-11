import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/data/capture_repository.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

// 실제 SQLCipher는 PC에서 못 돌려서 실행된 SQL만 기록하는 가짜 DB로 확인
class _FakeDb implements Database {
  final sql = <String>[];
  final deleted = <String>[];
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
}
