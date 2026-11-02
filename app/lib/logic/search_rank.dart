import 'dart:typed_data';

import 'clustering.dart' show isWeakTitle;
import 'default_means.dart';
import 'vectors.dart';

/// 기억 검색 점수 방식 (search_eval로 폰에서 비교해서 고름)
enum RankMode {
  raw, // 벡터 유사도 그대로 (2026-10-28 첫 버전)
  centered, // 저장된 제목 평균을 질의·제목 둘 다에서 뺌
  hybrid, // centered + 글자 조각 일치
  hybridWeak, // hybrid + 약한 제목(임시·도메인만·짧은 제목) 감점
}

class SearchDoc {
  final int id;
  final String title;
  final String? author;
  final String? domain;
  final List<double> vec; // 정규화된 retrievalDocument 벡터
  SearchDoc(this.id, this.title, this.author, this.domain, this.vec);
}

class Scored {
  final SearchDoc doc;
  final double score;
  Scored(this.doc, this.score);
}

const lexWeight = 0.3;
const weakPenalty = 0.15;

final _nonWord = RegExp(r'[^0-9a-z가-힣]');

/// 글자 2개씩 자른 조각 ("타이어 가격" → 타이, 이어, 가격). 띄어쓰기·기호·대소문자 무시
Set<String> bigrams(String s) {
  final t = s.toLowerCase().replaceAll(_nonWord, '');
  if (t.length < 2) return t.isEmpty ? {} : {t};
  return {for (var i = 0; i + 2 <= t.length; i++) t.substring(i, i + 2)};
}

/// 질의 조각 중 제목·작성자·사이트에 들어 있는 비율 (0~1)
double lexicalOverlap(Set<String> q, SearchDoc d) {
  if (q.isEmpty) return 0;
  final t = bigrams('${d.title} ${d.author ?? ''} ${d.domain ?? ''}');
  return q.where(t.contains).length / q.length;
}

/// 약한 제목을 뺀 문서 벡터 평균. 기본 평균(백업 실데이터)을 문서 [priorSamples]개 분량으로 섞음:
/// 문서가 몇 개뿐이면 평균이 문서 자신과 거의 같아져서 점수가 무너졌음 (11-02, 기록 지운 뒤 유사도 -0.15)
Float64List docMean(List<SearchDoc> docs, {List<double>? prior = defaultMeanAll, int priorSamples = 50}) {
  final dim = docs.first.vec.length;
  final mean = Float64List(dim);
  final k = (prior != null && prior.length == dim) ? priorSamples : 0;
  var n = 0;
  for (final d in docs) {
    if (isWeakTitle(d.title, d.domain)) continue;
    for (var k = 0; k < dim; k++) {
      mean[k] += d.vec[k];
    }
    n++;
  }
  if (n + k > 0) {
    for (var d = 0; d < dim; d++) {
      mean[d] = (mean[d] + (k > 0 ? k * prior![d] : 0)) / (n + k);
    }
  }
  return mean;
}

List<double> _minus(List<double> v, Float64List m) => normalize([for (var k = 0; k < v.length; k++) v[k] - m[k]]);

/// 점수순 상위 [limit]개. 같은 제목은 하나만 (가장 최근 id).
List<Scored> rankDocs(List<double> query, String queryText, List<SearchDoc> docs,
    {RankMode mode = RankMode.hybridWeak, int limit = 20, Float64List? mean}) {
  if (docs.isEmpty) return [];
  final useMean = mode != RankMode.raw;
  final m = useMean ? (mean ?? docMean(docs)) : null;
  final q = m == null ? query : _minus(query, m);
  final qb = bigrams(queryText);
  final best = <String, Scored>{};
  for (final d in docs) {
    var s = dot(q, m == null ? d.vec : _minus(d.vec, m));
    if (mode == RankMode.hybrid || mode == RankMode.hybridWeak) s += lexWeight * lexicalOverlap(qb, d);
    if (mode == RankMode.hybridWeak && isWeakTitle(d.title, d.domain)) s -= weakPenalty;
    final prev = best[d.title];
    if (prev == null || d.id > prev.doc.id) best[d.title] = Scored(d, s);
  }
  final out = best.values.toList()..sort((a, b) => b.score.compareTo(a.score));
  return out.take(limit).toList();
}
