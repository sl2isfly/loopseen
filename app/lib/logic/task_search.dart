import 'vectors.dart';

/// 검색 결과 한 덩어리 = 작업 하나(또는 작업에 안 묶인 제목 하나)
class TaskHits<G> {
  final G? task; // null이면 작업 밖(최근 14일 묶기 범위를 벗어난 제목 등)
  final List<Hit> hits; // 점수순
  TaskHits(this.task, this.hits);
  double get best => hits.first.score;
}

/// 검색 결과(점수순)를 작업별로 모음. 작업 순서는 그 안에서 가장 잘 맞은 결과의 점수순.
/// [taskOf]는 제목 → 작업 (없으면 null).
List<TaskHits<G>> groupHitsByTask<G>(List<Hit> hits, G? Function(String title) taskOf) {
  final byTask = <G, TaskHits<G>>{};
  final out = <TaskHits<G>>[];
  for (final h in hits) {
    final t = taskOf(h.title);
    if (t == null) {
      out.add(TaskHits<G>(null, [h]));
      continue;
    }
    final g = byTask[t];
    if (g == null) {
      final ng = TaskHits<G>(t, [h]);
      byTask[t] = ng;
      out.add(ng);
    } else {
      g.hits.add(h);
    }
  }
  out.sort((a, b) => b.best.compareTo(a.best));
  return out;
}
