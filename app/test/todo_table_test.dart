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
    deletedArgs.add(whereArgs);
    return whereArgs?.length ?? 0;
  }

  final deletedArgs = <List<Object?>?>[];

  // task_names 표의 열쇠들 (보낸 제목을 줄바꿈으로 이은 것)
  final nameKeys = <String>[];
  @override
  Future<List<Map<String, Object?>>> query(String table,
          {bool? distinct,
          List<String>? columns,
          String? where,
          List<Object?>? whereArgs,
          String? groupBy,
          String? having,
          String? orderBy,
          int? limit,
          int? offset}) async =>
      [
        for (final k in nameKeys) {'key': k}
      ];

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

  // 기록 화면에서 한 줄 지우기 (12-07): 그 행들과 벡터·상태만, 할 일·이름 캐시는 안 건드림
  test('deleteCaptures는 고른 행과 그 벡터·상태만 지운다', () async {
    final db = _FakeDb();
    final repo = CaptureRepository()..attach(db);
    expect(await repo.deleteCaptures([7, 9]), 2);
    expect(db.deleted, [
      'captures WHERE id IN (?,?)',
      "vectors WHERE task <> 'todo' AND capture_id IN (?,?)",
      'task_state WHERE capture_id IN (?,?)',
    ]);
    expect(db.deletedArgs, everyElement([7, 9]));
    expect(db.sql, isEmpty);
  });

  // 지운 제목이 열쇠에 적힌 이름 캐시만 지움 (제목 글자가 DB에 안 남게). 줄 전체가 같을 때만
  test('dropTaskNamesWith는 그 제목이 든 열쇠만 지운다', () async {
    final db = _FakeDb()..nameKeys.addAll(['잉어\n붕어', '송어\n잉어 낚시', '제주\n우도']);
    final repo = CaptureRepository()..attach(db);
    await repo.dropTaskNamesWith({'잉어'});
    expect(db.deleted, ['task_names WHERE key = ?']);
    expect(db.deletedArgs, [
      ['잉어\n붕어']
    ]);
    await repo.dropTaskNamesWith({});
    expect(db.deleted.length, 1);
  });

  // 설정 '얼마나' 줄: 묶는 기간·보관 기간, 가장 오래된 기록이 언제 지워지는지 (지우는 건 Kotlin Retention)
  test('keepLine은 묶는 기간과 지워지는 날을 말한다', () {
    final now = DateTime(2026, 12, 7);
    final none = keepLine(14, null, now);
    expect(none, contains('최근 14일'));
    expect(none, contains('6개월이 지나면'));
    expect(none, contains('기록 화면엔 최근 200개까지만'));
    expect(none, isNot(contains('가장 오래된')));
    // 해가 바뀌면 연도를 붙임
    expect(keepLine(14, DateTime(2026, 11, 23, 10, 56), now), endsWith('지금 가장 오래된 기록은 11월 23일 것이고, 2027년 5월 23일쯤 지워져요.'));
    expect(keepLine(14, DateTime(2026, 6, 1), now), endsWith('6월 1일 것이고, 12월 1일쯤 지워져요.'));
  });

  test('deleteCaptures는 빈 목록이면 아무것도 안 한다', () async {
    final db = _FakeDb();
    final repo = CaptureRepository()..attach(db);
    expect(await repo.deleteCaptures([]), 0);
    expect(db.deleted, isEmpty);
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
    expect(useSummary({'search': 3, 'search_open': 2, 'open': 4}), '검색 3번(결과 연 것 2) · 열기 4 · 추천 열기 0 · 나중에 0 · 치우기 0 · 할 일 했음 0');
  });
}
