import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sqflite_sqlcipher/sqflite.dart';

import 'capture.dart';

/// Kotlin 수집기가 쓰는 DB를 같이 연다.
/// 수집기가 아직 한 번도 안 돌았으면 파일이 없으니, 같은 스키마로 만들어 둔다(버전 1 → Kotlin 쪽 onCreate는 건너뜀).
class CaptureRepository {
  Database? _db;

  /// 열린 DB (말해 놓은 일 등 다른 저장소가 같은 연결을 씀)
  Database get database => _db!;

  /// [password]: Kotlin DbKey가 만든 키 (같은 파일을 수집기와 같이 엶)
  Future<void> open(String path, {required String password}) async {
    _db = await openDatabase(
      path,
      password: password,
      version: 1,
      onConfigure: (db) => db.rawQuery('PRAGMA journal_mode=WAL'),
      onCreate: (db, _) async {
        await db.execute('''CREATE TABLE captures(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            pkg TEXT NOT NULL, title TEXT, summary TEXT, author TEXT, domain TEXT,
            ts INTEGER NOT NULL, url TEXT)''');
        await db.execute('CREATE INDEX captures_ts ON captures(ts)');
      },
    );
    // 브라우저 주소(경로까지, 기기 안에만)는 10-31에 추가한 열. 버전 1을 Kotlin과 같이 쓰므로 없으면 직접 추가
    final cols = await _db!.rawQuery('PRAGMA table_info(captures)');
    if (!cols.any((c) => c['name'] == 'url')) await _db!.execute('ALTER TABLE captures ADD COLUMN url TEXT');
    // 임베딩은 Flutter만 쓰는 테이블. Kotlin 스키마(버전 1)는 건드리지 않게 버전 대신 IF NOT EXISTS로.
    // task: 지금은 검색용(retrievalDocument)만 씀
    await _db!.execute('''CREATE TABLE IF NOT EXISTS vectors(
        capture_id INTEGER NOT NULL, task TEXT NOT NULL, vec BLOB NOT NULL,
        PRIMARY KEY(capture_id, task))''');
    // 10-30까지 만들던 묶기용 벡터는 더 안 씀 (검색용 하나로 묶기까지)
    await _db!.delete('vectors', where: 'task = ?', whereArgs: ['clustering']);
    // 이어보기의 "나중에"·"치우기" (Flutter 전용). 행 단위라 같은 작업에 새로 본 게 들어오면 다시 나타남
    await _db!.execute('''CREATE TABLE IF NOT EXISTS task_state(
        capture_id INTEGER PRIMARY KEY, snoozed_until INTEGER, dismissed INTEGER NOT NULL DEFAULT 0)''');
    // 서버가 지어준 작업 이름 캐시. key = 보낸 제목들(정렬) → 같은 제목 묶음은 다시 안 부름
    await _db!.execute('CREATE TABLE IF NOT EXISTS task_names(key TEXT PRIMARY KEY, name TEXT NOT NULL, at INTEGER NOT NULL)');
    await _db!.execute('CREATE TABLE IF NOT EXISTS app_prefs(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
    // 카톡에서 "말해 놓은 일" (Kotlin 수집기가 씀, state: new|seen|done|dismissed). Kotlin onOpen과 같은 문장
    await _db!.execute(todosCreateSql);
    await _db!.execute(todosIndexSql);
  }

  /// 테스트용: 열린 DB를 직접 넣는다
  @visibleForTesting
  void attach(Database db) => _db = db;

  static const todosCreateSql = '''CREATE TABLE IF NOT EXISTS todos(
        id INTEGER PRIMARY KEY AUTOINCREMENT, phrase TEXT NOT NULL, ts INTEGER NOT NULL,
        state TEXT NOT NULL DEFAULT 'new', polished TEXT)''';
  static const todosIndexSql = 'CREATE INDEX IF NOT EXISTS todos_ts ON todos(ts)';

  Future<String?> pref(String key) async =>
      (await _db!.query('app_prefs', where: 'key = ?', whereArgs: [key])).firstOrNull?['value'] as String?;

  Future<void> setPref(String key, String value) =>
      _db!.insert('app_prefs', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<Map<String, String>> taskNames() async =>
      {for (final r in await _db!.query('task_names')) r['key'] as String: r['name'] as String};

  Future<void> saveTaskName(String key, String name) => _db!.insert(
      'task_names', {'key': key, 'name': name, 'at': DateTime.now().millisecondsSinceEpoch},
      conflictAlgorithm: ConflictAlgorithm.replace);

  /// capture_id → (나중에 끝나는 시각 ms, 치움 여부)
  Future<Map<int, (int?, bool)>> taskStates() async {
    final rows = await _db!.query('task_state');
    return {for (final r in rows) r['capture_id'] as int: (r['snoozed_until'] as int?, (r['dismissed'] as int) == 1)};
  }

  Future<void> setSnooze(List<int> ids, DateTime? until) async {
    final b = _db!.batch();
    for (final id in ids) {
      b.rawInsert('''INSERT INTO task_state(capture_id, snoozed_until) VALUES(?, ?)
          ON CONFLICT(capture_id) DO UPDATE SET snoozed_until = excluded.snoozed_until''',
          [id, until?.millisecondsSinceEpoch]);
    }
    await b.commit(noResult: true);
  }

  Future<void> setDismissed(List<int> ids, bool dismissed) async {
    final b = _db!.batch();
    for (final id in ids) {
      b.rawInsert('''INSERT INTO task_state(capture_id, dismissed) VALUES(?, ?)
          ON CONFLICT(capture_id) DO UPDATE SET dismissed = excluded.dismissed''', [id, dismissed ? 1 : 0]);
    }
    await b.commit(noResult: true);
  }

  /// 기간 안의 모든 수집 시각 (제목 없는 행 포함). 머문 시간 추정용
  Future<List<DateTime>> captureTimes(DateTime since) async => [
        for (final r in await _db!.rawQuery(
            'SELECT ts FROM captures WHERE ts >= ? ORDER BY ts', [since.millisecondsSinceEpoch]))
          DateTime.fromMillisecondsSinceEpoch(r['ts'] as int),
      ];

  /// 제목은 있는데 이 task 벡터가 아직 없는 행 (오래된 것부터)
  /// 묶기 입력이 바뀌었는지 보는 값: 마지막 기록 id와 벡터 수 (기록·벡터가 늘거나 지워지면 바뀜)
  Future<String> dataVersion() async {
    final r = await _db!.rawQuery(
        'SELECT (SELECT MAX(id) FROM captures) AS m, (SELECT COUNT(*) FROM captures) AS c, (SELECT COUNT(*) FROM vectors) AS v');
    return '${r.first['m']}/${r.first['c']}/${r.first['v']}';
  }

  /// [afterId]보다 큰 id만 (실패한 행을 이번 실행에서 건너뛰고 뒤로 넘어가려고)
  Future<List<({int id, String title})>> missingVectors(String task, {int limit = 200, int afterId = 0}) async {
    final rows = await _db!.rawQuery('''
        SELECT c.id, c.title FROM captures c
        WHERE c.title IS NOT NULL AND c.id > ?
          AND NOT EXISTS (SELECT 1 FROM vectors v WHERE v.capture_id = c.id AND v.task = ?)
        ORDER BY c.id LIMIT ?''', [afterId, task, limit]);
    return [for (final r in rows) (id: r['id'] as int, title: r['title'] as String)];
  }

  Future<void> putVectors(String task, Map<int, Uint8List> vecs) async {
    final b = _db!.batch();
    vecs.forEach((id, v) => b.insert('vectors', {'capture_id': id, 'task': task, 'vec': v},
        conflictAlgorithm: ConflictAlgorithm.replace));
    await b.commit(noResult: true);
  }

  Future<void> deleteVectors(Iterable<int> ids) async {
    final b = _db!.batch();
    for (final id in ids) {
      b.delete('vectors', where: 'capture_id = ?', whereArgs: [id]);
    }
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

  /// 작업 묶기 입력: 제목·작성자·도메인과 검색용 벡터가 있는 행 (오래된 것부터)
  Future<List<Map<String, Object?>>> clusterRows({DateTime? since}) => _db!.rawQuery('''
      SELECT c.id, c.ts, c.pkg, c.title, c.author, c.domain, c.summary, v.vec
      FROM captures c JOIN vectors v ON v.capture_id = c.id AND v.task = 'retrievalDocument'
      WHERE c.title IS NOT NULL AND c.ts >= ?
      ORDER BY c.ts''', [since?.millisecondsSinceEpoch ?? 0]);

  /// 이 행들 중 가장 최근에 저장된 브라우저 주소 (없으면 null)
  Future<String?> latestUrl(List<int> ids) async {
    if (ids.isEmpty) return null;
    final rows = await _db!.rawQuery(
        'SELECT url FROM captures WHERE id IN (${List.filled(ids.length, '?').join(',')}) AND url IS NOT NULL '
        'ORDER BY ts DESC LIMIT 1',
        ids);
    return rows.firstOrNull?['url'] as String?;
  }

  Future<Capture?> byId(int id) async {
    final rows = await _db!.query('captures', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Capture.fromRow(rows.first);
  }

  Future<List<Capture>> recent({int limit = 200}) async {
    final rows = await _db!.query('captures', orderBy: 'ts DESC', limit: limit);
    return rows.map(Capture.fromRow).toList();
  }

  /// 앱별 (기록 수, 마지막 시각) — 설정 화면에서 토글 옆에 "이 설정이 만든 것"으로 보여줌
  /// 제목 있는 행만 셈 (민감 앱의 "쓴 시각만" 행은 [timeOnlyCount]로 따로)
  Future<Map<String, (int, DateTime)>> appStats({DateTime? since}) async {
    final rows = await _db!.rawQuery(
        'SELECT pkg, COUNT(*) AS n, MAX(ts) AS last FROM captures WHERE ts >= ? AND title IS NOT NULL GROUP BY pkg',
        [since?.millisecondsSinceEpoch ?? 0]);
    return {
      for (final r in rows) r['pkg'] as String: (r['n'] as int, DateTime.fromMillisecondsSinceEpoch(r['last'] as int)),
    };
  }

  /// 제목 없이 앱+시각만 남은 행 수 (민감 앱)
  Future<int> timeOnlyCount(DateTime since) async => Sqflite.firstIntValue(await _db!.rawQuery(
          'SELECT COUNT(*) FROM captures WHERE ts >= ? AND title IS NULL', [since.millisecondsSinceEpoch])) ??
      0;

  Future<int> countSince(DateTime since) async => Sqflite.firstIntValue(
          await _db!.rawQuery('SELECT COUNT(*) FROM captures WHERE ts >= ?', [since.millisecondsSinceEpoch])) ??
      0;

  /// [since] 이후 "말해 놓은 일" 수 (todos.ts도 captures처럼 ms)
  Future<int> todoCountSince(DateTime since) async => Sqflite.firstIntValue(
          await _db!.rawQuery('SELECT COUNT(*) FROM todos WHERE ts >= ?', [since.millisecondsSinceEpoch])) ??
      0;

  /// [since] 이후 기록과 그 벡터·이어보기 상태를 지움. 지운 행 수
  Future<int> deleteSince(DateTime since) async {
    final n = await _db!.delete('captures', where: 'ts >= ?', whereArgs: [since.millisecondsSinceEpoch]);
    // todo 벡터(capture_id = todos.id)는 captures와 id 공간이 달라서 따로 정리
    await _db!.execute("DELETE FROM vectors WHERE task <> 'todo' AND capture_id NOT IN (SELECT id FROM captures)");
    await _db!.delete('todos', where: 'ts >= ?', whereArgs: [since.millisecondsSinceEpoch]);
    await _db!.execute("DELETE FROM vectors WHERE task = 'todo' AND capture_id NOT IN (SELECT id FROM todos)");
    await _db!.execute('DELETE FROM task_state WHERE capture_id NOT IN (SELECT id FROM captures)');
    await _db!.delete('task_names'); // 이름은 제목에서 나온 거라 같이 지움 (다시 만들면 됨)
    return n;
  }

  Future<void> deleteAll() async {
    await _db!.delete('captures');
    await _db!.delete('vectors'); // todo 벡터(task='todo')도 여기서 같이 지워짐
    await _db!.delete('todos');
    await _db!.delete('task_state');
    await _db!.delete('task_names');
  }
}
