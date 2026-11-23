import 'dart:typed_data';

import 'package:sqflite_sqlcipher/sqflite.dart';

/// 카톡에서 "말해 놓은 일" 한 건 (Kotlin 수집기가 todos 표에 씀)
class Todo {
  final int id;
  final String phrase;
  final int ts;
  final String state;
  final String? polished;
  const Todo({required this.id, required this.phrase, required this.ts, required this.state, this.polished});

  String get shown => polished ?? phrase;

  factory Todo.fromRow(Map<String, Object?> r) => Todo(
        id: r['id'] as int,
        phrase: r['phrase'] as String,
        ts: r['ts'] as int,
        state: r['state'] as String,
        polished: r['polished'] as String?,
      );
}

class TodoRepository {
  final Database _db;
  TodoRepository(this._db);

  /// 최근 [days]일 안의 new·seen, 최신 먼저
  Future<List<Todo>> active({int days = 14}) async {
    final cutoff = DateTime.now().millisecondsSinceEpoch - days * 86400000;
    final rows = await _db.rawQuery(
        "SELECT id, phrase, ts, state, polished FROM todos WHERE state IN ('new','seen') AND ts >= ? ORDER BY ts DESC",
        [cutoff]);
    return rows.map(Todo.fromRow).toList();
  }

  /// 최근 [days]일 안의 전부(했음·치움 포함), 최신 먼저. 전체 할 일 화면용
  Future<List<Todo>> recent({int days = 14}) async {
    final cutoff = DateTime.now().millisecondsSinceEpoch - days * 86400000;
    final rows = await _db.rawQuery(
        'SELECT id, phrase, ts, state, polished FROM todos WHERE ts >= ? ORDER BY ts DESC', [cutoff]);
    return rows.map(Todo.fromRow).toList();
  }

  /// new → seen (이미 보여준 것 표시)
  Future<void> markSeen(Iterable<int> ids) async {
    final list = ids.toList();
    if (list.isEmpty) return;
    final marks = List.filled(list.length, '?').join(',');
    await _db.update('todos', {'state': 'seen'}, where: 'id IN ($marks) AND state = ?', whereArgs: [...list, 'new']);
  }

  /// done / dismissed
  Future<void> setState(int id, String state) =>
      _db.update('todos', {'state': state}, where: 'id = ?', whereArgs: [id]);

  /// 문구가 바뀌면 옛 벡터는 틀리므로 같이 지움(다음에 다시 계산)
  Future<void> setPolished(int id, String text) async {
    await _db.update('todos', {'polished': text}, where: 'id = ?', whereArgs: [id]);
    await _db.delete('vectors', where: 'capture_id = ? AND task = ?', whereArgs: [id, 'todo']);
  }

  /// 문구 벡터 (vectors 표, task='todo', capture_id=todo id). captures와 id가 겹치므로 task로만 다룸
  Future<Map<int, Uint8List>> todoVectors() async {
    final rows = await _db.query('vectors', columns: ['capture_id', 'vec'], where: 'task = ?', whereArgs: ['todo']);
    return {for (final r in rows) r['capture_id'] as int: r['vec'] as Uint8List};
  }

  Future<void> putTodoVector(int id, Uint8List vec) => _db.insert(
      'vectors', {'capture_id': id, 'task': 'todo', 'vec': vec},
      conflictAlgorithm: ConflictAlgorithm.replace);
}
