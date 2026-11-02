import 'dart:isolate';
import 'dart:typed_data';

import '../data/capture_repository.dart';
import 'clustering.dart';
import 'task_namer.dart';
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

/// 홈 화면 데이터. 숫자는 모두 같은 행들에서 계산.
class HomeData {
  final List<Unfinished> unfinished; // 점수순, 나중에·치운 것 제외
  final List<Unfinished> snoozed; // 나중에 (끝나는 시각순)
  final int seenToday; // 오늘 수집된 화면 수 (제목 없는 민감 앱 행 포함)
  final int tasksThisWeek; // 최근 7일에 활동이 있던 작업 수 (2개 이상 묶인 것)
  final DateTime now;
  HomeData(this.unfinished, this.snoozed, this.seenToday, this.tasksThisWeek, this.now);
}

/// DB에서 읽어 작업으로 묶음. 묶기는 쌍 비교가 O(n²)이라 별도 isolate에서 (PC 2393개 약 1초).
class TaskService {
  final CaptureRepository repo;
  final UnfinishedConfig cfg;
  final TaskNamer namer;
  TaskService(this.repo, {this.cfg = const UnfinishedConfig(), TaskNamer? namer}) : namer = namer ?? TaskNamer(repo);

  static const window = Duration(days: 14);

  // 묶기는 제목이 쌓일수록 오래 걸려서 검색할 때마다 다시 하지 않고 잠깐 재사용
  static const _fresh = Duration(minutes: 5);
  List<TaskGroup>? _cache;
  DateTime? _cachedAt;
  String? _version;
  Map<String, TaskGroup> _byTitle = {};

  /// 제목 → 그 제목이 들어 있는 작업 (마지막 load 기준)
  TaskGroup? taskOf(String title) => _byTitle[title];

  Future<List<TaskGroup>> load({bool force = false}) async {
    final at = _cachedAt;
    if (!force && _cache != null && at != null && DateTime.now().difference(at) < _fresh) return _cache!;
    // 앱으로 돌아올 때마다(force) 다시 묶었음 → 기록·벡터가 그대로면 이전 결과를 씀 (11-02 검증: 데이터가 쌓이면 복귀마다 수 초)
    // 날짜도 넣음: 새 기록이 없어도 날이 바뀌면 14일 범위가 달라짐
    final now = DateTime.now();
    final version = '${await repo.dataVersion()}/${now.year}-${now.month}-${now.day}';
    if (_cache != null && version == _version) {
      _cachedAt = DateTime.now();
      return _cache!;
    }
    final groups = await _compute();
    for (final g in groups) {
      g.name = await namer.cached(g.items);
    }
    _cache = groups;
    _cachedAt = DateTime.now();
    _version = version;
    _byTitle = {for (final g in groups) for (final i in g.items) i.title: g};
    return groups;
  }

  Future<HomeData> home({bool force = false}) async {
    final groups = await load(force: force);
    final now = DateTime.now();
    final times = await repo.captureTimes(now.subtract(window));
    final states = await repo.taskStates();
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
    final s = signalsFor(g.items, await repo.captureTimes(now.subtract(window)), cfg: cfg);
    return Unfinished(g, s, unfinishedScore(s, now, cfg: cfg) ?? 0, null);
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

  /// 기록을 지운 뒤: 묶기·이름 캐시 버림
  void invalidate() {
    _cache = null;
    namer.forget();
  }

  Future<void> snooze(TaskGroup t, {Duration by = const Duration(days: 1)}) =>
      repo.setSnooze(t.ids, DateTime.now().add(by));
  Future<void> unsnooze(TaskGroup t) => repo.setSnooze(t.ids, null);
  /// "열기"용 브라우저 주소 (이 항목의 행 중 최근 것)
  Future<String?> urlOf(ClusterItem i) => repo.latestUrl(i.ids);
  Future<void> dismiss(TaskGroup t) => repo.setDismissed(t.ids, true);
  Future<void> undismiss(TaskGroup t) => repo.setDismissed(t.ids, false);

  // 대표 제목은 찾아본 것(웹 문서·긴 영상) 중에서 고름. 섞인 묶음에서 인스타 캡션 "💻 GitHub"가 대표로 뽑혔음 (10-30)
  static List<int> _intentPool(List<ClusterItem> items, List<int> g) {
    final best = g.map((i) => itemIntent(items[i])).reduce((a, b) => a > b ? a : b);
    final pool = [for (final i in g) if (itemIntent(items[i]) == best && !isWeakTitle(items[i].title, items[i].domain)) i];
    return pool.isEmpty ? g : pool;
  }

  Future<List<TaskGroup>> _compute() async {
    final rows = await repo.clusterRows(since: DateTime.now().subtract(window));
    // 같은 제목은 한 묶기 단위로 (쇼츠 다시 보기 등)
    final byTitle = <String, ClusterItem>{};
    for (final r in rows) {
      final title = r['title'] as String;
      final ts = DateTime.fromMillisecondsSinceEpoch(r['ts'] as int);
      final hit = byTitle[title];
      if (hit != null) {
        hit.ids.add(r['id'] as int);
        hit.seen.add(ts);
        hit.summary = (r['summary'] as String?) ?? hit.summary; // 행이 시간순이라 마지막 것이 최신
        continue;
      }
      byTitle[title] = ClusterItem(
        ids: [r['id'] as int],
        first: ts,
        pkg: r['pkg'] as String,
        title: title,
        author: r['author'] as String?,
        domain: r['domain'] as String?,
        vec: decodeVec(r['vec'] as Uint8List).toList(),
        seen: [ts],
        summary: r['summary'] as String?,
      );
    }
    final items = byTitle.values.toList();
    final groups = await Isolate.run(() => clusterTasks(items));
    final out = [
      for (final g in groups)
        TaskGroup(items[representative(items, _intentPool(items, g))].title,
            [for (final i in g) items[i]]..sort((a, b) => a.first.compareTo(b.first))),
    ];
    // 여러 개가 묶인 작업 먼저, 그 안에선 최근 활동순
    out.sort((a, b) {
      final multi = (b.items.length > 1 ? 1 : 0) - (a.items.length > 1 ? 1 : 0);
      return multi != 0 ? multi : b.last.compareTo(a.last);
    });
    return out;
  }
}
