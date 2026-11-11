import 'dart:math' as math;
import 'dart:typed_data';

/// "말해 놓은 일" 문구를 기기 안 임베딩으로 기존 작업에 잇는다 (순수 함수, 서버 전송 없음).
class TodoLinker {
  /// 평균 뺀 코사인 기준. 시작값일 뿐 실제 데이터로 튜닝 필요
  static const linkMin = 0.30;

  /// todoId → taskKey. 작업 안 항목 중 최고 유사도가 [linkMin] 이상인 작업 하나(가장 높은 쪽).
  /// 모든 벡터에서 [mean]을 뺀 뒤 코사인을 잰다.
  static Map<int, String> link(
      Map<int, Float32List> todoVecs, Map<String, List<Float32List>> taskVecs, Float32List mean) {
    final out = <int, String>{};
    if (taskVecs.isEmpty) return out;
    final tasks = <String, List<Float32List>>{
      for (final e in taskVecs.entries) e.key: [for (final v in e.value) _centered(v, mean)],
    };
    for (final t in todoVecs.entries) {
      final q = _centered(t.value, mean);
      var best = linkMin;
      String? bestKey;
      for (final e in tasks.entries) {
        for (final v in e.value) {
          final s = _cos(q, v);
          if (s >= best && (bestKey == null || s > best)) {
            best = s;
            bestKey = e.key;
          }
        }
      }
      if (bestKey != null) out[t.key] = bestKey;
    }
    return out;
  }

  static Float32List _centered(Float32List v, Float32List mean) {
    final o = Float32List(v.length);
    for (var i = 0; i < v.length; i++) {
      o[i] = v[i] - (i < mean.length ? mean[i] : 0);
    }
    return o;
  }

  static double _cos(Float32List a, Float32List b) {
    var d = 0.0, na = 0.0, nb = 0.0;
    final n = math.min(a.length, b.length);
    for (var i = 0; i < n; i++) {
      d += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    if (na == 0 || nb == 0) return 0;
    return d / (math.sqrt(na) * math.sqrt(nb));
  }
}
