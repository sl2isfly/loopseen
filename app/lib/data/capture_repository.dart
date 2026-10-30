import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import 'capture.dart';

/// Kotlin 수집기가 쓰는 DB를 같이 연다.
/// 수집기가 아직 한 번도 안 돌았으면 파일이 없으니, 같은 스키마로 만들어 둔다(버전 1 → Kotlin 쪽 onCreate는 건너뜀).
class CaptureRepository {
  Database? _db;

  Future<void> open(String path) async {
    _db = await openDatabase(
      path,
      version: 1,
      onConfigure: (db) => db.rawQuery('PRAGMA journal_mode=WAL'),
      onCreate: (db, _) async {
        await db.execute('''CREATE TABLE captures(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            pkg TEXT NOT NULL, title TEXT, summary TEXT, author TEXT, domain TEXT,
            ts INTEGER NOT NULL)''');
        await db.execute('CREATE INDEX captures_ts ON captures(ts)');
      },
    );
    // 임베딩은 Flutter만 쓰는 테이블. Kotlin 스키마(버전 1)는 건드리지 않게 버전 대신 IF NOT EXISTS로.
    // task: 같은 제목도 검색용(retrievalDocument)·묶기용(clustering) 벡터가 다름
    await _db!.execute('''CREATE TABLE IF NOT EXISTS vectors(
        capture_id INTEGER NOT NULL, task TEXT NOT NULL, vec BLOB NOT NULL,
        PRIMARY KEY(capture_id, task))''');
  }

  /// 제목은 있는데 이 task 벡터가 아직 없는 행 (오래된 것부터)
  Future<List<({int id, String title})>> missingVectors(String task, {int limit = 200}) async {
    final rows = await _db!.rawQuery('''
        SELECT c.id, c.title FROM captures c
        WHERE c.title IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM vectors v WHERE v.capture_id = c.id AND v.task = ?)
        ORDER BY c.id LIMIT ?''', [task, limit]);
    return [for (final r in rows) (id: r['id'] as int, title: r['title'] as String)];
  }

  Future<void> putVectors(String task, Map<int, Uint8List> vecs) async {
    final b = _db!.batch();
    vecs.forEach((id, v) => b.insert('vectors', {'capture_id': id, 'task': task, 'vec': v},
        conflictAlgorithm: ConflictAlgorithm.replace));
    await b.commit(noResult: true);
  }

  /// 이 task 벡터가 있는 모든 행의 id·제목·벡터
  Future<Map<int, ({String title, Uint8List vec})>> vectors(String task) async {
    final rows = await _db!.rawQuery('''
        SELECT c.id, c.title, v.vec FROM vectors v JOIN captures c ON c.id = v.capture_id
        WHERE v.task = ? AND c.title IS NOT NULL''', [task]);
    return {for (final r in rows) r['id'] as int: (title: r['title'] as String, vec: r['vec'] as Uint8List)};
  }

  /// 검색 대상: 제목·작성자·도메인과 검색용(retrievalDocument) 벡터
  Future<List<Map<String, Object?>>> searchRows() => _db!.rawQuery('''
      SELECT c.id, c.title, c.author, c.domain, v.vec
      FROM captures c JOIN vectors v ON v.capture_id = c.id AND v.task = 'retrievalDocument'
      WHERE c.title IS NOT NULL''');

  /// 작업 묶기 입력: 제목·작성자·도메인과 clustering 벡터가 있는 행 (오래된 것부터)
  Future<List<Map<String, Object?>>> clusterRows({DateTime? since}) => _db!.rawQuery('''
      SELECT c.id, c.ts, c.pkg, c.title, c.author, c.domain, v.vec
      FROM captures c JOIN vectors v ON v.capture_id = c.id AND v.task = 'clustering'
      WHERE c.title IS NOT NULL AND c.ts >= ?
      ORDER BY c.ts''', [since?.millisecondsSinceEpoch ?? 0]);

  Future<Capture?> byId(int id) async {
    final rows = await _db!.query('captures', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Capture.fromRow(rows.first);
  }

  Future<List<Capture>> recent({int limit = 200}) async {
    final rows = await _db!.query('captures', orderBy: 'ts DESC', limit: limit);
    return rows.map(Capture.fromRow).toList();
  }

  Future<void> deleteAll() async {
    await _db!.delete('captures');
    await _db!.delete('vectors');
  }
}
