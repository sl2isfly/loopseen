import 'package:sqflite_sqlcipher/sqflite.dart';

/// 카톡에서 "말해 놓은 일" 한 건 (Kotlin 수집기가 todos 표에 씀)
class Todo {
  final int id;
  final String phrase;
  final int ts;
  final String state;
  final String? polished;
  final String? src; // 어느 앱의 대화인지(패키지). 11-30 전 행은 null
  final String? who; // 누구와의 대화인지(방·상대 이름). 설정에서 켰을 때만
  const Todo(
      {required this.id, required this.phrase, required this.ts, required this.state, this.polished, this.src, this.who});

  /// "카카오톡", "인스타 DM" (모르면 null)
  String? get from => switch (src) {
        'com.kakao.talk' => '카카오톡',
        'com.instagram.android' => '인스타 DM',
        _ => null,
      };

  String get shown => polished ?? phrase;

  factory Todo.fromRow(Map<String, Object?> r) => Todo(
        id: r['id'] as int,
        phrase: r['phrase'] as String,
        ts: r['ts'] as int,
        state: r['state'] as String,
        polished: r['polished'] as String?,
        src: r['src'] as String?,
        who: r['who'] as String?,
      );
}

class TodoRepository {
  final Database _db;
  TodoRepository(this._db);

  /// 최근 [days]일 안의 new·seen, 최신 먼저
  Future<List<Todo>> active({int days = 14}) async {
    final cutoff = DateTime.now().millisecondsSinceEpoch - days * 86400000;
    final rows = await _db.rawQuery(
        "SELECT id, phrase, ts, state, polished, src, who FROM todos WHERE state IN ('new','seen') AND ts >= ? ORDER BY ts DESC",
        [cutoff]);
    return rows.map(Todo.fromRow).toList();
  }

  /// 최근 [days]일 안의 전부(했음·치움 포함), 최신 먼저. 전체 할 일 화면용
  Future<List<Todo>> recent({int days = 14}) async {
    final cutoff = DateTime.now().millisecondsSinceEpoch - days * 86400000;
    final rows = await _db.rawQuery(
        'SELECT id, phrase, ts, state, polished, src, who FROM todos WHERE ts >= ? ORDER BY ts DESC', [cutoff]);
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

  Future<void> setPolished(int id, String text) =>
      _db.update('todos', {'polished': text}, where: 'id = ?', whereArgs: [id]);
}
