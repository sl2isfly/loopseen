import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sqflite_sqlcipher/sqflite.dart';

import 'capture.dart';

/// 룹시를 쓴 횟수의 종류 (usage_log.kind)
abstract final class Use {
  static const search = 'search'; // 검색어를 쳐서 찾음
  static const searchOpen = 'search_open'; // 검색 결과를 눌러 들어감
  static const open = 'open'; // "열기"로 원래 앱에 감
  static const snooze = 'snooze';
  static const dismiss = 'dismiss';
  static const todoDone = 'todo_done';
  static const recOpen = 'rec_open'; // 추천(예전에 본 관련 기록)을 눌러 원래 앱에 감
}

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
            ts INTEGER NOT NULL, url TEXT, seen_until INTEGER)''');
        await db.execute('CREATE INDEX captures_ts ON captures(ts)');
      },
    );
    // 브라우저 주소(경로까지, 기기 안에만)는 10-31에 추가한 열. 버전 1을 Kotlin과 같이 쓰므로 없으면 직접 추가
    final cols = await _db!.rawQuery('PRAGMA table_info(captures)');
    if (!cols.any((c) => c['name'] == 'url')) await _db!.execute('ALTER TABLE captures ADD COLUMN url TEXT');
    // 그 화면을 마지막으로 본 시각 (11-29, 수집기가 30초마다 갱신). 아직 점수엔 안 씀: 쌓인 뒤 머문 시간을 이걸로 바꿀 것
    if (!cols.any((c) => c['name'] == 'seen_until')) {
      await _db!.execute('ALTER TABLE captures ADD COLUMN seen_until INTEGER');
    }
    // 임베딩은 Flutter만 쓰는 테이블. Kotlin 스키마(버전 1)는 건드리지 않게 버전 대신 IF NOT EXISTS로.
    // task: 지금은 검색용(retrievalDocument)만 씀
    await _db!.execute('''CREATE TABLE IF NOT EXISTS vectors(
        capture_id INTEGER NOT NULL, task TEXT NOT NULL, vec BLOB NOT NULL,
        PRIMARY KEY(capture_id, task))''');
    // 10-30까지 만들던 묶기용 벡터는 더 안 씀 (검색용 하나로 묶기까지)
    await _db!.delete('vectors', where: 'task = ?', whereArgs: ['clustering']);
    // 11-30까지 할 일 문구를 작업에 이으려고 만들던 벡터도 더 안 씀
    await _db!.delete('vectors', where: 'task = ?', whereArgs: ['todo']);
    // 이어보기의 "나중에"·"치우기" (Flutter 전용). 행 단위라 같은 작업에 새로 본 게 들어오면 다시 나타남
    await _db!.execute('''CREATE TABLE IF NOT EXISTS task_state(
        capture_id INTEGER PRIMARY KEY, snoozed_until INTEGER, dismissed INTEGER NOT NULL DEFAULT 0)''');
    // 작업에서 뺀 행 (12-07): 묶기에서만 빠지고 기록·검색엔 그대로. 옛 DB엔 열이 없어서 직접 추가
    final stateCols = await _db!.rawQuery('PRAGMA table_info(task_state)');
    if (!stateCols.any((c) => c['name'] == 'detached')) {
      await _db!.execute('ALTER TABLE task_state ADD COLUMN detached INTEGER NOT NULL DEFAULT 0');
    }
    // 서버가 지어준 작업 이름 캐시. key = 보낸 제목들(정렬) → 같은 제목 묶음은 다시 안 부름
    await _db!.execute('CREATE TABLE IF NOT EXISTS task_names(key TEXT PRIMARY KEY, name TEXT NOT NULL, at INTEGER NOT NULL)');
    // 서버가 골라 준 "같은 주제" 묶음 캐시. key = 보낸 작업 이름들 → 이름들이 그대로면 다시 안 부름 (가장 최근 것 하나만 둠)
    await _db!.execute('CREATE TABLE IF NOT EXISTS task_topics(key TEXT PRIMARY KEY, json TEXT NOT NULL, at INTEGER NOT NULL)');
    await _db!.execute('CREATE TABLE IF NOT EXISTS app_prefs(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
    // 룹시를 실제로 얼마나 쓰는지 (11-29): 종류와 시각만. 검색어·제목은 안 남김. 수집 기록을 지워도 이건 남음
    await _db!.execute(
        'CREATE TABLE IF NOT EXISTS usage_log(id INTEGER PRIMARY KEY AUTOINCREMENT, ts INTEGER NOT NULL, kind TEXT NOT NULL)');
    // 카톡에서 "말해 놓은 일" (Kotlin 수집기가 씀, state: new|seen|done|dismissed). Kotlin onOpen과 같은 문장
    await _db!.execute(todosCreateSql);
    await _db!.execute(todosIndexSql);
    // src(11-30): 어느 앱에서 한 말인지. 옛 DB엔 없어서 추가 (Kotlin onOpen도 같은 일을 함)
    final todoCols = await _db!.rawQuery('PRAGMA table_info(todos)');
    if (!todoCols.any((c) => c['name'] == 'src')) await _db!.execute('ALTER TABLE todos ADD COLUMN src TEXT');
    // who(11-30): 누구와의 대화인지(방·상대 이름). 설정에서 켰을 때만 Kotlin이 채움
    if (!todoCols.any((c) => c['name'] == 'who')) await _db!.execute('ALTER TABLE todos ADD COLUMN who TEXT');
  }

  /// 테스트용: 열린 DB를 직접 넣는다
  @visibleForTesting
  void attach(Database db) => _db = db;

  static const todosCreateSql = '''CREATE TABLE IF NOT EXISTS todos(
        id INTEGER PRIMARY KEY AUTOINCREMENT, phrase TEXT NOT NULL, ts INTEGER NOT NULL,
        state TEXT NOT NULL DEFAULT 'new', polished TEXT, src TEXT, who TEXT)''';
  static const todosIndexSql = 'CREATE INDEX IF NOT EXISTS todos_ts ON todos(ts)';

  Future<String?> pref(String key) async =>
      (await _db!.query('app_prefs', where: 'key = ?', whereArgs: [key])).firstOrNull?['value'] as String?;

  Future<void> setPref(String key, String value) =>
      _db!.insert('app_prefs', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);

  /// 쓴 횟수 하나 남김 ([Use]). 못 남겨도 화면 동작은 그대로
  Future<void> logUse(String kind) async {
    try {
      await _db!.insert('usage_log', {'ts': DateTime.now().millisecondsSinceEpoch, 'kind': kind});
    } catch (_) {}
  }

  /// [since] 이후 종류별 횟수
  Future<Map<String, int>> useCounts(DateTime since) async => {
        for (final r in await _db!.rawQuery(
            'SELECT kind, COUNT(*) AS n FROM usage_log WHERE ts >= ? GROUP BY kind', [since.millisecondsSinceEpoch]))
          r['kind'] as String: r['n'] as int,
      };

  /// 횟수를 세기 시작한 때 (아직 없으면 null)
  Future<DateTime?> useStart() async {
    final ms = Sqflite.firstIntValue(await _db!.rawQuery('SELECT MIN(ts) FROM usage_log'));
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<Map<String, String>> taskNames() async =>
      {for (final r in await _db!.query('task_names')) r['key'] as String: r['name'] as String};

  Future<void> saveTaskName(String key, String name) => _db!.insert(
      'task_names', {'key': key, 'name': name, 'at': DateTime.now().millisecondsSinceEpoch},
      conflictAlgorithm: ConflictAlgorithm.replace);

  Future<String?> taskTopics(String key) async =>
      (await _db!.query('task_topics', where: 'key = ?', whereArgs: [key])).firstOrNull?['json'] as String?;

  Future<void> saveTaskTopics(String key, String json) async {
    await _db!.delete('task_topics');
    await _db!.insert('task_topics', {'key': key, 'json': json, 'at': DateTime.now().millisecondsSinceEpoch});
  }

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

  /// 작업에서 빼기/되돌리기 (작업 상세에서 엉뚱하게 묶인 항목). 기록은 그대로 둠
  Future<void> setDetached(List<int> ids, bool detached) async {
    final b = _db!.batch();
    for (final id in ids) {
      b.rawInsert('''INSERT INTO task_state(capture_id, detached) VALUES(?, ?)
          ON CONFLICT(capture_id) DO UPDATE SET detached = excluded.detached''', [id, detached ? 1 : 0]);
    }
    await b.commit(noResult: true);
  }

  /// 작업에서 뺀 행 id
  Future<Set<int>> detachedIds() async =>
      {for (final r in await _db!.rawQuery('SELECT capture_id FROM task_state WHERE detached = 1')) r['capture_id'] as int};

  /// 작업에서 뺀 행의 (id, 제목). 기록 화면에서 되돌릴 때 같은 제목의 행을 한꺼번에 풀려고
  Future<List<(int, String)>> detachedRows() async => [
        for (final r in await _db!.rawQuery('''SELECT c.id, c.title FROM captures c
            JOIN task_state s ON s.capture_id = c.id WHERE s.detached = 1 AND c.title IS NOT NULL'''))
          (r['id'] as int, r['title'] as String),
      ];

  /// 기간 안의 모든 수집 시각 (제목 없는 행 포함). 머문 시간 추정용
  Future<List<DateTime>> captureTimes(DateTime since) async => [
        for (final r in await _db!.rawQuery(
            'SELECT ts FROM captures WHERE ts >= ? ORDER BY ts', [since.millisecondsSinceEpoch]))
          DateTime.fromMillisecondsSinceEpoch(r['ts'] as int),
      ];

  /// 제목은 있는데 이 task 벡터가 아직 없는 행 (오래된 것부터)
  /// 묶기 입력이 바뀌었는지 보는 값: 마지막 기록 id와 벡터 수 (기록·벡터가 늘거나 지워지면 바뀜),
  /// 마지막으로 본 시각(같은 영상을 더 봐서 진행 시간만 바뀐 경우: 전엔 새 기록이 생길 때까지 홈의 멈춘 자리가 옛 값)
  Future<String> dataVersion() async {
    final r = await _db!.rawQuery('SELECT (SELECT MAX(id) FROM captures) AS m, (SELECT COUNT(*) FROM captures) AS c, '
        '(SELECT COUNT(*) FROM vectors) AS v, (SELECT MAX(seen_until) FROM captures) AS s');
    return '${r.first['m']}/${r.first['c']}/${r.first['v']}/${r.first['s']}';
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
      SELECT c.id, c.title, c.author, c.domain, c.summary, v.vec
      FROM captures c JOIN vectors v ON v.capture_id = c.id AND v.task = 'retrievalDocument'
      WHERE c.title IS NOT NULL''');

  /// 작업 묶기 입력: 제목·작성자·도메인과 검색용 벡터가 있는 행 (오래된 것부터)
  Future<List<Map<String, Object?>>> clusterRows({DateTime? since}) => _db!.rawQuery('''
      SELECT c.id, c.ts, c.seen_until, c.pkg, c.title, c.author, c.domain, c.summary, v.vec
      FROM captures c JOIN vectors v ON v.capture_id = c.id AND v.task = 'retrievalDocument'
      WHERE c.title IS NOT NULL AND c.ts >= ?
      ORDER BY c.ts''', [since?.millisecondsSinceEpoch ?? 0]);

  /// 추천 후보: [before]보다 전에 [pkgs] 앱에서 본 행 (벡터 없이, 오래된 것부터).
  /// off = 1: 치웠거나 작업에서 뺀 행 (그 제목은 추천에서 뺌 — 같은 제목의 다른 행이 남아 있어도)
  Future<List<Map<String, Object?>>> recRows(DateTime before, List<String> pkgs) => _db!.rawQuery('''
      SELECT c.id, c.ts, c.pkg, c.title, c.author, c.domain, c.summary, c.url,
        CASE WHEN COALESCE(s.dismissed, 0) != 0 OR COALESCE(s.detached, 0) != 0 THEN 1 ELSE 0 END AS off
      FROM captures c LEFT JOIN task_state s ON s.capture_id = c.id
      WHERE c.title IS NOT NULL AND c.ts < ? AND c.pkg IN (${List.filled(pkgs.length, '?').join(',')})
      ORDER BY c.ts''', [before.millisecondsSinceEpoch, ...pkgs]);

  /// 이 행들의 검색용 벡터 (없는 행은 빠짐)
  Future<Map<int, Uint8List>> vectorsOf(List<int> ids) async {
    final out = <int, Uint8List>{};
    for (var at = 0; at < ids.length; at += 500) {
      final part = ids.sublist(at, at + 500 > ids.length ? ids.length : at + 500);
      final rows = await _db!.rawQuery(
          "SELECT capture_id, vec FROM vectors WHERE task = 'retrievalDocument' "
          'AND capture_id IN (${List.filled(part.length, '?').join(',')})',
          part);
      for (final r in rows) {
        out[r['capture_id'] as int] = r['vec'] as Uint8List;
      }
    }
    return out;
  }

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

  /// 가장 오래된 기록 시각 (기록이 없으면 null)
  Future<DateTime?> oldest() async {
    final ts = (await _db!.rawQuery('SELECT MIN(ts) AS t FROM captures')).firstOrNull?['t'] as int?;
    return ts == null ? null : DateTime.fromMillisecondsSinceEpoch(ts);
  }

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
    await _db!.delete('task_topics');
    return n;
  }

  /// 이 행들의 제목 (제목 없는 행은 뺌)
  Future<List<String>> titlesOf(List<int> ids) async {
    if (ids.isEmpty) return [];
    final rows = await _db!.rawQuery(
        'SELECT title FROM captures WHERE title IS NOT NULL AND id IN (${List.filled(ids.length, '?').join(',')})', ids);
    return [for (final r in rows) r['title'] as String];
  }

  /// 이 제목의 행이 아직 있는지
  Future<bool> hasTitle(String title) async =>
      (await _db!.rawQuery('SELECT 1 FROM captures WHERE title = ? LIMIT 1', [title])).isNotEmpty;

  /// 열쇠(서버에 보낸 제목들을 줄바꿈으로 이은 것)에 이 줄 중 하나가 든 작업 이름 캐시를 지움
  Future<void> dropTaskNamesWith(Set<String> lines) async {
    if (lines.isEmpty) return;
    for (final r in await _db!.query('task_names', columns: ['key'])) {
      final key = r['key'] as String;
      if (key.split('\n').any(lines.contains)) await _db!.delete('task_names', where: 'key = ?', whereArgs: [key]);
    }
  }

  /// 이 행들과 그 벡터·이어보기 상태만 지움 (기록 화면에서 한 줄을 완전히 지우기). 지운 행 수.
  /// 작업 이름 캐시는 그대로 둠: 열쇠가 제목 묶음이라 안 맞으면 안 쓰일 뿐
  Future<int> deleteCaptures(List<int> ids) async {
    var n = 0;
    for (var at = 0; at < ids.length; at += 500) {
      final part = ids.sublist(at, at + 500 > ids.length ? ids.length : at + 500);
      final q = List.filled(part.length, '?').join(',');
      n += await _db!.delete('captures', where: 'id IN ($q)', whereArgs: part);
      // todo 벡터(task='todo')는 capture_id가 todos.id라 건드리지 않음
      await _db!.delete('vectors', where: "task <> 'todo' AND capture_id IN ($q)", whereArgs: part);
      await _db!.delete('task_state', where: 'capture_id IN ($q)', whereArgs: part);
    }
    return n;
  }

  Future<void> deleteAll() async {
    await _db!.delete('captures');
    await _db!.delete('vectors'); // todo 벡터(task='todo')도 여기서 같이 지워짐
    await _db!.delete('todos');
    await _db!.delete('task_state');
    await _db!.delete('task_names');
    await _db!.delete('task_topics');
  }
}
