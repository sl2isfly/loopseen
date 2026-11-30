import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/data/capture_repository.dart';
import 'package:loopseen/data/todo_repository.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

// SQLCipher는 PC에서 못 돌려서 todos 표 하나만 흉내 내는 가짜 DB (실제 SQL 문법은 폰에서 확인)
class _FakeDb implements Database {
  final rows = <Map<String, Object?>>[];

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? a]) async {
    expect(sql, contains("state IN ('new','seen')"));
    final cutoff = a![0] as int;
    final out = rows.where((r) => ['new', 'seen'].contains(r['state']) && (r['ts'] as int) >= cutoff).toList()
      ..sort((x, y) => (y['ts'] as int).compareTo(x['ts'] as int));
    return out.map((r) => Map<String, Object?>.of(r)).toList();
  }

  @override
  Future<int> update(String table, Map<String, Object?> values,
      {String? where, List<Object?>? whereArgs, ConflictAlgorithm? conflictAlgorithm}) async {
    expect(table, 'todos');
    var n = 0;
    if (where == 'id = ?') {
      for (final r in rows.where((r) => r['id'] == whereArgs![0])) {
        r.addAll(values);
        n++;
      }
    } else {
      // 'id IN (?,?) AND state = ?'
      final ids = whereArgs!.sublist(0, whereArgs.length - 1);
      final st = whereArgs.last;
      for (final r in rows.where((r) => ids.contains(r['id']) && r['state'] == st)) {
        r.addAll(values);
        n++;
      }
    }
    return n;
  }

  final deletedVectors = <List<Object?>>[];

  @override
  Future<int> delete(String table, {String? where, List<Object?>? whereArgs}) async {
    expect(table, 'vectors');
    deletedVectors.add(whereArgs!);
    return 1;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  final now = DateTime.now().millisecondsSinceEpoch;
  const day = 86400000;
  late _FakeDb db;
  late TodoRepository repo;

  setUp(() {
    db = _FakeDb();
    db.rows.addAll([
      {'id': 1, 'phrase': '내일 3시', 'ts': now - 3 * day, 'state': 'new', 'polished': null},
      {'id': 2, 'phrase': '과제 내야 해', 'ts': now - 1 * day, 'state': 'seen', 'polished': '과제 제출'},
      {'id': 3, 'phrase': '끝난 일', 'ts': now - 2 * day, 'state': 'done', 'polished': null},
      {'id': 4, 'phrase': '치운 일', 'ts': now - 15 * day, 'state': 'new', 'polished': null},
      {'id': 5, 'phrase': '치운 일 2', 'ts': now - day, 'state': 'dismissed', 'polished': null},
    ]);
    repo = TodoRepository(db);
  });

  test('todos 표 문장은 CaptureRepository 것을 그대로 쓴다', () {
    expect(CaptureRepository.todosCreateSql, contains('todos'));
  });

  test('active: 최근 new·seen만, 최신 먼저', () async {
    final list = await repo.active();
    expect(list.map((t) => t.id), [2, 1]);
  });

  test('markSeen: new만 seen으로', () async {
    await repo.markSeen([1, 3]);
    expect(db.rows.firstWhere((r) => r['id'] == 1)['state'], 'seen');
    expect(db.rows.firstWhere((r) => r['id'] == 3)['state'], 'done');
    await repo.markSeen([]); // 빈 목록은 아무 일 없음
  });

  test('setState / setPolished', () async {
    await repo.setState(1, 'done');
    await repo.setPolished(2, '다듬음');
    expect(db.deletedVectors, isEmpty); // 11-30: 작업 잇기를 빼서 할 일 벡터를 안 만듦
    expect((await repo.active()).map((t) => t.id), [2]);
    expect(db.rows.firstWhere((r) => r['id'] == 2)['polished'], '다듬음');
  });

  test('shown은 polished 우선', () async {
    final list = await repo.active();
    expect(list[0].shown, '과제 제출');
    expect(list[1].shown, '내일 3시');
  });
}
