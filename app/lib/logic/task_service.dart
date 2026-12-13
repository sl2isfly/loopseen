import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

import '../data/capture_repository.dart';
import 'clustering.dart';
import 'recommend.dart';
import 'task_namer.dart';
import 'task_topics.dart';
import 'title_clean.dart';
import 'unfinished.dart';
import 'vectors.dart';

/// 묶인 작업 하나 (화면용)
class TaskGroup {
  final String title; // 대표 제목
  final List<ClusterItem> items; // 처음 본 순
  String? name; // 서버가 지어준 이름 (없으면 대표 제목)
  TaskGroup(this.title, this.items);

  String get label => name ?? title;

  DateTime get last => items.map((e) => e.last).reduce((a, b) => a.isAfter(b) ? a : b);
  Set<String> get apps => {for (final i in items) i.pkg};
  int get views => items.fold(0, (n, i) => n + i.ids.length);
  List<int> get ids => [for (final i in items) ...i.ids];

  /// 돌아갈 자리: 찾아본 것(웹 문서·긴 영상) 중 가장 최근 것. 없으면 그냥 가장 최근 것.
  /// 섞인 묶음에서 마지막에 스친 인스타 캡션이 멈춘 자리로 뽑혔음 (10-30)
  ClusterItem get latest {
    final best = items.map(itemIntent).reduce((a, b) => a > b ? a : b);
    return items.where((i) => itemIntent(i) == best).reduce((a, b) => a.last.isAfter(b.last) ? a : b);
  }
}

/// 이어보기 카드 한 장
class Unfinished {
  final TaskGroup task;
  final TaskSignals signals;
  final double score;
  final DateTime? snoozedUntil;
  Unfinished(this.task, this.signals, this.score, this.snoozedUntil);
}

/// 추천 한 줄: 예전에 찾아본 기록과, 그게 이어지는 지금 작업
class TaskRec {
  final Rec rec;
  final TaskGroup task;
  const TaskRec(this.rec, this.task);
}

/// 홈 화면 데이터. 숫자는 모두 같은 행들에서 계산.
class HomeData {
  final List<Unfinished> unfinished; // 점수순, 나중에·치운 것 제외
  final List<Unfinished> snoozed; // 나중에 (끝나는 시각순)
  final int seenToday; // 오늘 수집된 화면 수 (제목 없는 민감 앱 행 포함)
  final int tasksThisWeek; // 최근 7일에 활동이 있던 작업 수 (2개 이상 묶인 것)
  final DateTime now;
  HomeData(this.unfinished, this.snoozed, this.seenToday, this.tasksThisWeek, this.now);
}

/// DB에서 읽어 작업으로 묶음. 묶기는 쌍 비교가 O(n²)이라 별도 isolate에서.
/// 찾아본 것(웹 문서·긴 영상)과 피드(쇼츠·릴스)를 따로 돌림 (11-29): 11-23 기록은 최근 14일 제목 7,794개 중 피드가
/// 7,572개였는데, 피드 작업은 점수(×0.4)가 기준 0.45를 못 넘어 홈에 안 뜸. 그런데 묶기 시간은 거의 다 피드
/// (PC 가짜 벡터: 전체 12.8초, 찾아본 것 222개만 0.02초). → 홈은 찾아본 것만으로 먼저 그리고, 피드는 뒤에서
/// 최근 [maxFeed]개만 묶음(그보다 오래된 피드 제목은 작업 없이 검색·기록에만 나옴).
class TaskService {
  final CaptureRepository repo;
  final UnfinishedConfig cfg;
  final TaskNamer namer;
  final TopicSource topics;
  TaskService(this.repo, {this.cfg = const UnfinishedConfig(), TaskNamer? namer, TopicSource? topics})
      : namer = namer ?? TaskNamer(repo),
        topics = topics ?? RelayTopicSource();
  final _topicsFailed = <String>{}; // 이번 실행에서 실패한 이름 묶음은 다시 안 부름

  static const window = Duration(days: 14);
  static const maxFeed = 2000;

  // 설정 스위치 (app_prefs, 값이 '0'이면 끔 — 둘 다 기본 켬)
  static const prefMeasured = 'score_measured'; // 하다 만 일을 실제로 본 시간으로 고름 (끄면 예전 어림)
  static const prefRecommend = 'recommend'; // 예전에 찾아본 관련 기록 추천
  static const recTasks = 10; // 홈에서 추천을 찾아보는 작업 수 (점수 높은 것부터)
  static const recShown = 3; // 홈에 보이는 추천 수

  Future<bool> prefOn(String key) async => await repo.pref(key) != '0';
  Future<void> setPrefOn(String key, bool on) => repo.setPref(key, on ? '1' : '0');
  Future<UnfinishedConfig> _scoreCfg() async => cfg.withMeasured(await prefOn(prefMeasured));

  List<RecDoc>? _recPool; // 추천 후보 (예전에 찾아본 것, 평균 뺀 벡터). 기록이 바뀌면 다시 만듦
  int _recGen = -1;

  // 묶기는 제목이 쌓일수록 오래 걸려서 검색할 때마다 다시 하지 않고 잠깐 재사용
  static const _fresh = Duration(minutes: 5);
  DateTime? _checkedAt;
  String? _version;
  int _gen = 0; // 기록이 바뀔 때마다 올림 → 옛 기록으로 돌던 묶기 결과는 캐시에 안 넣음
  List<ClusterItem>? _items;
  List<ClusterItem> _off = const []; // 작업에서 빼 둔 항목 (묶기 입력에서 빠진 것). 되돌릴 때 그 항목의 행을 다 풀려고
  ClusterMeans _means = const ClusterMeans(null, null);
  List<TaskGroup>? _sought, _feed;
  List<TaskGroup>? _soughtRaw; // 주제로 합치기 전 (합칠 후보는 늘 여기서 고름: 합친 결과에서 다시 고르면 이름 묶음이 매번 달라짐)
  Future<List<TaskGroup>>? _soughtRun, _feedRun;
  Future<void>? _refreshRun;
  Map<String, TaskGroup> _byTitle = {};

  /// 제목 → 그 제목이 들어 있는 작업 (마지막으로 묶은 결과 기준)
  TaskGroup? taskOf(String title) => _byTitle[cleanTitle(title)];

  /// 전체 작업 (찾아본 것 + 피드). 피드 묶기가 끝날 때까지 기다림
  Future<List<TaskGroup>> load({bool force = false}) async {
    final sought = await loadSought(force: force);
    final feed = await _part(false);
    // 여러 개가 묶인 작업 먼저, 그 안에선 최근 활동순
    return [...sought, ...feed]..sort(_byMultiThenRecent);
  }

  /// 찾아본 것만 묶은 작업. 홈은 이것만으로 먼저 그림
  Future<List<TaskGroup>> loadSought({bool force = false}) async {
    var run = _refreshRun;
    if (run != null && force) {
      // 돌고 있던 확인이 force가 아닐 수 있으니 끝난 뒤 한 번 더
      await run;
      run = _refreshRun;
    }
    await (run ?? (_refreshRun = _refresh(force).whenComplete(() => _refreshRun = null)));
    return _part(true);
  }

  static int _byMultiThenRecent(TaskGroup a, TaskGroup b) {
    final multi = (b.items.length > 1 ? 1 : 0) - (a.items.length > 1 ? 1 : 0);
    return multi != 0 ? multi : b.last.compareTo(a.last);
  }

  // 기록이 바뀌었으면 묶기 입력을 다시 읽고 캐시를 비움
  Future<void> _refresh(bool force) async {
    final at = _checkedAt;
    if (!force && _items != null && at != null && DateTime.now().difference(at) < _fresh) return;
    // 앱으로 돌아올 때마다(force) 다시 묶었음 → 기록·벡터가 그대로면 이전 결과를 씀 (11-02 검증: 데이터가 쌓이면 복귀마다 수 초)
    // 날짜도 넣음: 새 기록이 없어도 날이 바뀌면 14일 범위가 달라짐
    final now = DateTime.now();
    final version = '${await repo.dataVersion()}/${now.year}-${now.month}-${now.day}';
    _checkedAt = DateTime.now();
    if (_items != null && version == _version) return;
    final rows = await repo.clusterRows(since: now.subtract(window));
    // Float32 그대로 들고 다님 (double 목록으로 풀면 7천여 개에 메모리가 몇 배)
    // 작업에서 뺀 것은 묶기 입력에서 뺌 (기록·검색엔 그대로)
    final all = buildClusterItems(rows, (r) => Float32List.fromList(decodeVec(r['vec'] as Uint8List)));
    final items = dropDetached(all, await repo.detachedIds());
    final kept = items.toSet();
    _off = [for (final i in all) if (!kept.contains(i)) i];
    _items = items;
    _means = clusterMeans(items);
    _version = version;
    _gen++;
    _sought = _feed = null;
    _soughtRaw = null;
    _soughtRun = _feedRun = null;
    _byTitle = {};
  }

  // 한쪽(찾아본 것 / 피드) 묶기. 같은 기록으로 이미 돌고 있으면 그 결과를 같이 기다림
  Future<List<TaskGroup>> _part(bool sought) {
    final done = sought ? _sought : _feed;
    if (done != null) return Future.value(done);
    final running = sought ? _soughtRun : _feedRun;
    if (running != null) return running;
    final gen = _gen;
    final run = () async {
      try {
        var groups = await _compute(sought);
        if (gen != _gen) return groups; // 그 사이 기록이 바뀜: 이번 호출엔 돌려주되 캐시는 안 함
        if (sought) {
          _soughtRaw = groups;
          // 전에 서버가 골라 준 주제 묶음이 있으면 그대로 합침 (여기선 서버를 안 부름)
          groups = (await _applyTopics(groups, ask: false)).$1;
          _sought = groups;
        } else {
          _feed = groups;
        }
        for (final g in groups) {
          for (final i in g.items) {
            _byTitle[i.title] = g;
          }
        }
        return groups;
      } finally {
        // 실패해도 다음 호출이 다시 돌릴 수 있게
        if (gen == _gen) {
          if (sought) {
            _soughtRun = null;
          } else {
            _feedRun = null;
          }
        }
      }
    }();
    if (sought) {
      _soughtRun = run;
    } else {
      _feedRun = run;
    }
    return run;
  }

  /// 홈 데이터. 찾아본 것으로 먼저 계산하고, 피드 묶음이 이미 있으면 같이 넣음('나중에'로 미뤄 둔 피드 작업용).
  /// [all]: 피드 묶기가 끝날 때까지 기다렸다가 전부로 계산
  Future<HomeData> home({bool force = false, bool all = false}) async {
    final groups = all ? await load(force: force) : [...await loadSought(force: force), ...?_feed];
    final now = DateTime.now();
    final times = await repo.captureTimes(now.subtract(window));
    final states = await repo.taskStates();
    final cfg = await _scoreCfg();
    final unfinished = <Unfinished>[], snoozed = <Unfinished>[];
    for (final g in groups) {
      final ids = g.ids;
      if (ids.every((id) => states[id]?.$2 ?? false)) continue; // 치움 (새로 본 게 들어오면 다시 나옴)
      final until = ids.map((id) => states[id]?.$1).whereType<int>().fold<int?>(null, (m, v) => m == null || v > m ? v : m);
      final s = signalsFor(g.items, times, cfg: cfg);
      final score = unfinishedScore(s, now, cfg: cfg);
      if (until != null && until > now.millisecondsSinceEpoch) {
        snoozed.add(Unfinished(g, s, score ?? 0, DateTime.fromMillisecondsSinceEpoch(until)));
      } else if (score != null && score >= cfg.threshold) {
        unfinished.add(Unfinished(g, s, score, null));
      }
    }
    unfinished.sort((a, b) => b.score.compareTo(a.score));
    snoozed.sort((a, b) => a.snoozedUntil!.compareTo(b.snoozedUntil!));
    if (kDebugMode) {
      // 점수 방식 둘을 개수로 비교 (잰 시간 가중치는 실데이터로 아직 못 맞춤): 잰 값이 있는 작업 수도 같이
      final other = cfg.withMeasured(!cfg.measured);
      var alt = 0, timed = 0;
      for (final g in groups) {
        if (g.ids.every((id) => states[id]?.$2 ?? false)) continue;
        if (signalsFor(g.items, times, cfg: cfg.withMeasured(true)).timed > Duration.zero) timed++;
        final sc = unfinishedScore(signalsFor(g.items, times, cfg: other), now, cfg: other);
        if (sc != null && sc >= other.threshold) alt++;
      }
      debugPrint('home: groups=${groups.length} timed=$timed unfinished(${cfg.measured ? 'measured' : 'old'})='
          '${unfinished.length + snoozed.length} other=$alt');
    }
    final today = DateTime(now.year, now.month, now.day);
    final weekAgo = now.subtract(const Duration(days: 7));
    return HomeData(
      unfinished,
      snoozed,
      times.where((t) => !t.isBefore(today)).length,
      groups.where((g) => g.items.length > 1 && g.last.isAfter(weekAgo)).length,
      now,
    );
  }

  /// 검색 결과에서 작업 상세로 갈 때: 홈 목록에 없는 작업도 같은 신호로 계산
  Future<Unfinished> detailOf(TaskGroup g) async {
    final now = DateTime.now();
    final cfg = await _scoreCfg();
    final s = signalsFor(g.items, await repo.captureTimes(now.subtract(window)), cfg: cfg);
    return Unfinished(g, s, unfinishedScore(s, now, cfg: cfg) ?? 0, null);
  }

  /// 추천: [tasks](점수순)와 뜻이 가까운, 묶기 범위(14일)보다 전에 찾아본 내 기록. 기기 안에서만 고름.
  /// 여러 작업의 추천을 점수순으로 섞어 [limit]개 (같은 기록은 한 번만). 설정에서 끄면 빈 목록
  Future<List<TaskRec>> recommend(Iterable<TaskGroup> tasks, {int limit = recShown}) async {
    if (!await prefOn(prefRecommend)) return const [];
    await loadSought();
    final items = _items;
    if (items == null) return const [];
    final gen = _gen;
    var pool = _recPool;
    if (pool == null || _recGen != gen) {
      // 벡터 없이 먼저 추리고(옛 기록 대부분은 피드), 남은 것만 벡터를 읽음
      final rows = await repo.recRows(DateTime.now().subtract(window), soughtApps);
      final skip = {for (final i in items) i.title, for (final i in _off) i.title};
      final picked = pickRecRows(rows, skip: skip).values.toList();
      final vecs = await repo.vectorsOf([for (final r in picked) r['id'] as int]);
      if (kDebugMode) debugPrint('recommend: rows=${rows.length} picked=${picked.length} vectors=${vecs.length}');
      pool = buildRecPool(picked, (r) {
        final b = vecs[r['id'] as int];
        return b == null ? null : decodeVec(b);
      }, _means, skip: skip);
      if (gen != _gen) return const []; // 그 사이 기록이 바뀜: 다음 호출에서 다시
      _recPool = pool;
      _recGen = gen;
    }
    final all = <TaskRec>[];
    var n = 0;
    for (final t in tasks.take(recTasks)) {
      n++;
      for (final r in recommendFor(t.items, pool, _means)) {
        all.add(TaskRec(r, t));
      }
    }
    final out = mixRecs(all, limit);
    // 개수만 (제목 안 찍음): 추천이 안 뜰 때 후보가 없는 건지 맞는 게 없는 건지 가리려고
    if (kDebugMode) debugPrint('recommend: pool=${pool.length} tasks=$n found=${all.length} shown=${out.length}');
    return out;
  }

  /// 여러 작업의 추천을 섞기: 점수순으로, 먼저 작업마다 하나씩(한 작업·한 채널 것만 줄줄이 뜨지 않게), 모자라면 나머지로 채움
  static List<TaskRec> mixRecs(List<TaskRec> all, int limit) {
    final sorted = [...all]..sort((a, b) => b.rec.score.compareTo(a.rec.score));
    final seen = <int>{}, used = <TaskGroup>{}, out = <TaskRec>[], rest = <TaskRec>[];
    for (final r in sorted) {
      if (seen.contains(r.rec.doc.id)) continue;
      if (used.add(r.task)) {
        seen.add(r.rec.doc.id);
        out.add(r);
      } else {
        rest.add(r);
      }
    }
    for (final r in rest) {
      if (out.length >= limit) break;
      if (seen.add(r.rec.doc.id)) out.add(r);
    }
    return out.length > limit ? out.sublist(0, limit) : out;
  }

  /// 이름 없는 작업에 서버 이름을 받아 붙임 (설정에서 켰을 때만). 새로 붙은 수
  Future<int> nameTasks(Iterable<TaskGroup> tasks) async {
    final todo = [for (final t in tasks) if (t.name == null && t.items.length > 1) t];
    final got = await namer.fill([for (final t in todo) t.items]);
    if (got == 0) return 0;
    for (final t in todo) {
      t.name = await namer.cached(t.items);
    }
    return got;
  }

  /// 같은 큰 주제의 작업을 합침 (서버가 작업 이름들을 보고 골라 줌, 이름 짓기를 켠 경우만).
  /// 홈이 이름을 받은 뒤 부름. 합쳐서 목록이 바뀌었으면 true
  Future<bool> mergeTopics() async {
    await loadSought();
    final raw = _soughtRaw;
    if (raw == null) return false;
    final gen = _gen;
    final (after, asked) = await _applyTopics(raw, ask: true);
    // 저장해 둔 답으로 합친 것은 묶을 때 이미 반영됨. 서버에 새로 물어 합쳐졌을 때만 바뀜
    if (!asked || identical(after, raw) || gen != _gen) return false;
    _sought = after;
    for (final g in after) {
      for (final i in g.items) {
        _byTitle[i.title] = g;
      }
    }
    return true;
  }

  // 이름이 지어진 묶음들 중 서버가 같은 주제라고 한 것을 한 작업으로. [ask]가 false면 저장해 둔 답만 씀(서버 안 부름).
  // 돌려주는 것: (합친 목록 — 안 합쳤으면 받은 그대로, 이번에 서버를 불렀는지)
  Future<(List<TaskGroup>, bool)> _applyTopics(List<TaskGroup> groups, {required bool ask}) async {
    if (relayUrl.isEmpty || !await namer.enabled()) return (groups, false);
    var cand = [for (final g in groups) if (g.items.length > 1 && g.name != null) g];
    if (cand.length < 2) return (groups, false);
    // 많으면 최근 것부터. 보내는 순서는 이름순으로 고정 (같은 이름들이면 같은 열쇠·같은 번호)
    cand.sort((a, b) => b.last.compareTo(a.last));
    cand = cand.take(maxTopicNames).toList()
      ..sort((a, b) {
        final n = a.name!.compareTo(b.name!);
        return n != 0 ? n : a.items.first.first.compareTo(b.items.first.first);
      });
    final names = [for (final g in cand) g.name!];
    final key = topicsKey(names);
    List<Topic>? found;
    var asked = false;
    final saved = await repo.taskTopics(key);
    if (saved != null) {
      found = cleanTopics(jsonDecode(saved), names.length);
    } else if (ask && !_topicsFailed.contains(key)) {
      asked = true;
      found = await topics.group(names);
      if (found == null) {
        _topicsFailed.add(key);
      } else {
        await repo.saveTaskTopics(key, encodeTopics(found));
      }
    }
    if (found == null || found.isEmpty) return (groups, asked);
    return (mergeByTopics(groups, cand, found)..sort(_byMultiThenRecent), asked);
  }

  /// 기록을 지운 뒤: 묶기·이름 캐시 버림
  void invalidate() {
    _items = null;
    _version = null;
    _gen++;
    _sought = _feed = null;
    _soughtRaw = null;
    _soughtRun = _feedRun = null;
    _byTitle = {};
    namer.forget();
  }

  Future<void> snooze(TaskGroup t, {Duration by = const Duration(days: 1)}) async {
    await repo.setSnooze(t.ids, DateTime.now().add(by));
    await repo.logUse(Use.snooze);
  }

  Future<void> unsnooze(TaskGroup t) => repo.setSnooze(t.ids, null);

  /// 작업 상세에서 엉뚱하게 묶인 항목을 작업에서 빼기(되돌리려면 on: false). 기록·검색엔 그대로 남고
  /// 어느 작업에도 안 들어감 → 홈에도 안 뜸. 같은 제목을 다시 봐도(14일 안) 빠진 채
  Future<void> detach(ClusterItem i, {bool on = true}) async {
    await repo.setDetached(i.ids, on);
    invalidate();
  }

  /// 작업에서 빼 둔 제목들 (정리한 제목). 기록 화면이 '작업에 다시 넣기'를 보여 줄지 정함
  Future<Set<String>> detachedTitles() async => {for (final r in await repo.detachedRows()) cleanTitle(r.$2)};

  /// 기록 화면에서 되돌리기: 그 행([id], [title])이 든 항목의 행 전부를 풂.
  /// 한 행만 풀면 같은 항목의 다른 행(같은 제목을 다시 본 것, 잘린 캡션으로 합쳐진 것)이 남아서 [dropDetached]가 계속 뺌
  Future<void> reattach(int id, String title) async {
    await loadSought(); // 빠진 항목 목록(_off)이 있게
    final t = cleanTitle(title);
    final ids = {for (final r in await repo.detachedRows()) if (cleanTitle(r.$2) == t) r.$1};
    for (final i in _off) {
      if (i.ids.contains(id) || i.ids.any(ids.contains)) ids.addAll(i.ids);
    }
    if (ids.isEmpty) return;
    await repo.setDetached(ids.toList(), false);
    invalidate();
  }

  /// 기록 화면에서 한 줄을 완전히 지움: 행·벡터·이어보기 상태에 더해, 그 제목이 열쇠에 적힌 작업 이름 캐시도
  /// (열쇠가 서버에 보낸 제목들이라 안 지우면 제목 글자가 DB에 남음). 지운 행 수
  Future<int> deleteRows(List<int> ids) async {
    final titles = await repo.titlesOf(ids);
    final n = await repo.deleteCaptures(ids);
    // 같은 제목의 다른 행이 남아 있으면 이름은 둠 (세 번 본 것 중 한 줄만 지운 경우; 이름 짓기를 꺼 두면 다시 못 받음)
    final gone = <String>{};
    for (final t in titles.toSet()) {
      if (!await repo.hasTitle(t)) gone.add(namingLine(cleanTitle(t)));
    }
    await repo.dropTaskNamesWith(gone);
    invalidate();
    return n;
  }

  /// "열기"용 브라우저 주소 (이 항목의 행 중 최근 것)
  Future<String?> urlOf(ClusterItem i) => repo.latestUrl(i.ids);
  Future<void> dismiss(TaskGroup t) async {
    await repo.setDismissed(t.ids, true);
    await repo.logUse(Use.dismiss);
  }

  Future<void> undismiss(TaskGroup t) => repo.setDismissed(t.ids, false);

  // 대표 제목은 찾아본 것(웹 문서·긴 영상) 중에서 고름. 섞인 묶음에서 인스타 캡션 "💻 GitHub"가 대표로 뽑혔음 (10-30)
  static List<int> _intentPool(List<ClusterItem> items, List<int> g) {
    final best = g.map((i) => itemIntent(items[i])).reduce((a, b) => a > b ? a : b);
    final pool = [for (final i in g) if (itemIntent(items[i]) == best && !isWeakTitle(items[i].title, items[i].domain)) i];
    return pool.isEmpty ? g : pool;
  }

  static Future<List<List<int>>> _cluster(List<ClusterItem> part, ClusterMeans means, bool sought) =>
      Isolate.run(() => clusterTasks(part, means: means, only: sought));

  Future<List<TaskGroup>> _compute(bool sought) async {
    final all = _items ?? const <ClusterItem>[];
    final means = _means;
    var part = [for (final i in all) if (deliberate(i) == sought) i];
    if (!sought && part.length > maxFeed) {
      // 최근에 본 것부터 maxFeed개 (순서는 처음 본 순 그대로)
      final cut = ([for (final i in part) i.last]..sort((a, b) => b.compareTo(a)))[maxFeed - 1];
      part = [for (final i in part) if (!i.last.isBefore(cut)) i];
    }
    if (part.isEmpty) return [];
    final groups = await _cluster(part, means, sought);
    final out = [
      for (final g in groups)
        TaskGroup(part[representative(part, _intentPool(part, g))].title,
            [for (final i in g) part[i]]..sort((a, b) => a.first.compareTo(b.first))),
    ]..sort(_byMultiThenRecent);
    for (final g in out) {
      g.name = await namer.cached(g.items);
    }
    return out;
  }
}

/// [cand]의 번호로 된 [topics]대로 [groups]의 작업을 합침 (순수 함수). 합친 작업의 이름은 주제 이름,
/// 대표 제목은 그중 가장 많이 묶인 작업의 것
List<TaskGroup> mergeByTopics(List<TaskGroup> groups, List<TaskGroup> cand, List<Topic> topics) {
  final gone = <TaskGroup>{};
  final merged = <TaskGroup>[];
  for (final t in topics) {
    final members = [for (final i in t.items) if (i < cand.length) cand[i]];
    if (members.length < 2) continue;
    final lead = members.reduce((a, b) => b.items.length > a.items.length ? b : a);
    merged.add(TaskGroup(lead.title, [for (final m in members) ...m.items]..sort((a, b) => a.first.compareTo(b.first)))
      ..name = t.name);
    gone.addAll(members);
  }
  return [for (final g in groups) if (!gone.contains(g)) g, ...merged];
}
