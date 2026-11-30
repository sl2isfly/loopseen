import 'dart:math' as math;
import 'dart:typed_data';

/// 임베딩 벡터 다루는 순수 함수들 (모델·DB 없이 테스트 가능).

List<double> normalize(List<double> v) {
  var n = 0.0;
  for (final x in v) {
    n += x * x;
  }
  n = math.sqrt(n);
  if (n == 0) return v;
  return [for (final x in v) x / n];
}

/// 정규화된 벡터끼리는 내적 = 코사인 유사도
double dot(List<double> a, List<double> b) {
  var s = 0.0;
  for (var i = 0; i < a.length; i++) {
    s += a[i] * b[i];
  }
  return s;
}

/// SQLite BLOB으로 저장 (float32, 768차원 → 3KB)
Uint8List encodeVec(List<double> v) => Float32List.fromList(v).buffer.asUint8List();

/// sqflite가 주는 BLOB은 큰 버퍼 중간(4의 배수가 아닌 위치)일 수 있어서 그대로 view를 못 만듦 (S25 실측) → 그땐 복사
Float32List decodeVec(Uint8List b) {
  if (b.offsetInBytes % 4 != 0) b = Uint8List.fromList(b);
  return Float32List.view(b.buffer, b.offsetInBytes, b.lengthInBytes ~/ 4);
}

class Hit {
  final int id;
  final String title;
  final double score;
  final int literal; // 글자 일치 정도 (search_rank의 Scored.literal)
  const Hit(this.id, this.title, this.score, {this.literal = 0});
}

/// 질의 벡터와 가까운 순. 같은 제목은 가장 최근(id 큰) 행 하나만 남긴다.
List<Hit> rank(List<double> query, Map<int, ({String title, List<double> vec})> docs, {int limit = 20}) {
  final best = <String, Hit>{};
  for (final e in docs.entries) {
    final h = Hit(e.key, e.value.title, dot(query, e.value.vec));
    final prev = best[h.title];
    if (prev == null || h.id > prev.id) best[h.title] = h;
  }
  final out = best.values.toList()..sort((a, b) => b.score.compareTo(a.score));
  return out.take(limit).toList();
}
