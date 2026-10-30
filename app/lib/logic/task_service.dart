import 'dart:isolate';
import 'dart:typed_data';

import '../data/capture_repository.dart';
import 'clustering.dart';
import 'vectors.dart';

/// 묶인 작업 하나 (화면용)
class TaskGroup {
  final String title; // 대표 제목
  final List<ClusterItem> items; // 시간순
  TaskGroup(this.title, this.items);

  DateTime get last => items.map((e) => e.first).reduce((a, b) => a.isAfter(b) ? a : b);
  Set<String> get apps => {for (final i in items) i.pkg};
  int get views => items.fold(0, (n, i) => n + i.ids.length);
}

/// DB에서 읽어 작업으로 묶음. 묶기는 O(n³)이라 별도 isolate에서 (실데이터 541개 기준).
class TaskService {
  final CaptureRepository repo;
  TaskService(this.repo);

  // 묶기는 0.5초쯤 걸려서(S25, 557개) 검색할 때마다 다시 하지 않고 잠깐 재사용
  static const _fresh = Duration(minutes: 5);
  List<TaskGroup>? _cache;
  DateTime? _cachedAt;
  Map<String, TaskGroup> _byTitle = {};

  /// 제목 → 그 제목이 들어 있는 작업 (마지막 load 기준)
  TaskGroup? taskOf(String title) => _byTitle[title];

  Future<List<TaskGroup>> load({bool force = false}) async {
    final at = _cachedAt;
    if (!force && _cache != null && at != null && DateTime.now().difference(at) < _fresh) return _cache!;
    final groups = await _compute();
    _cache = groups;
    _cachedAt = DateTime.now();
    _byTitle = {for (final g in groups) for (final i in g.items) i.title: g};
    return groups;
  }

  Future<List<TaskGroup>> _compute({Duration window = const Duration(days: 14)}) async {
    final rows = await repo.clusterRows(since: DateTime.now().subtract(window));
    // 같은 제목은 한 묶기 단위로 (쇼츠 다시 보기 등)
    final byTitle = <String, ClusterItem>{};
    for (final r in rows) {
      final title = r['title'] as String;
      final hit = byTitle[title];
      if (hit != null) {
        hit.ids.add(r['id'] as int);
        continue;
      }
      byTitle[title] = ClusterItem(
        ids: [r['id'] as int],
        first: DateTime.fromMillisecondsSinceEpoch(r['ts'] as int),
        pkg: r['pkg'] as String,
        title: title,
        author: r['author'] as String?,
        domain: r['domain'] as String?,
        vec: decodeVec(r['vec'] as Uint8List).toList(),
      );
    }
    final items = byTitle.values.toList();
    final groups = await Isolate.run(() => clusterTasks(items));
    final out = [
      for (final g in groups)
        TaskGroup(items[representative(items, g)].title, [for (final i in g) items[i]]..sort((a, b) => a.first.compareTo(b.first))),
    ];
    // 여러 개가 묶인 작업 먼저, 그 안에선 최근 활동순
    out.sort((a, b) {
      final multi = (b.items.length > 1 ? 1 : 0) - (a.items.length > 1 ? 1 : 0);
      return multi != 0 ? multi : b.last.compareTo(a.last);
    });
    return out;
  }
}
