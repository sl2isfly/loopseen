import 'dart:math' as math;
import 'dart:typed_data';

import 'clustering.dart' show isWeakTitle;
import 'default_means.dart';
import 'unfinished.dart' show videoLength;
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
  final String? summary; // 글자 일치에만 씀(벡터는 제목 것)
  SearchDoc(this.id, this.title, this.author, this.domain, this.vec, {this.summary});
}

class Scored {
  final SearchDoc doc;
  final double score;
  final int literal; // 2: 검색어가 글자 그대로 있음, 1: 오타 하나 차이거나 넓힌 말이 있음, 0: 뜻만
  Scored(this.doc, this.score, {this.literal = 0});
}

// 글자가 맞은 것 먼저, 그 안에서 점수순
int _byLiteral(Scored a, Scored b) =>
    a.literal != b.literal ? b.literal.compareTo(a.literal) : b.score.compareTo(a.score);

const lexWeight = 0.3;
const weakPenalty = 0.15;
const summaryWeight = 0.6; // 요약에서 맞은 글자는 제목보다 덜 침

final _nonWord = RegExp(r'[^0-9a-z가-힣]');

/// 글자 2개씩 자른 조각 ("타이어 가격" → 타이, 이어, 가격). 띄어쓰기·기호·대소문자 무시
Set<String> bigrams(String s) {
  final t = s.toLowerCase().replaceAll(_nonWord, '');
  if (t.length < 2) return t.isEmpty ? {} : {t};
  return {for (var i = 0; i + 2 <= t.length; i++) t.substring(i, i + 2)};
}

/// 질의 조각 중 제목·작성자·사이트에 들어 있는 비율 (0~1). 요약에만 있으면 [summaryWeight]배.
/// 유튜브 요약("20분 41초 중 …")은 진행 시간이라 안 씀
double lexicalOverlap(Set<String> q, SearchDoc d) => _overlap(q, _headGrams(d), _summaryGrams(d));

Set<String> _headGrams(SearchDoc d) => bigrams('${d.title} ${d.author ?? ''} ${d.domain ?? ''}');
Set<String>? _summaryGrams(SearchDoc d) {
  final sum = d.summary;
  return sum == null || videoLength(sum) != null ? null : bigrams(sum);
}

double _overlap(Set<String> q, Set<String> head, Set<String>? summary) {
  if (q.isEmpty) return 0;
  final title = q.where(head.contains).length / q.length;
  if (summary == null) return title;
  return math.max(title, summaryWeight * q.where(summary.contains).length / q.length);
}

/// 검색어의 낱말이 모두 제목·작성자·사이트·요약에 글자 그대로 있는지(순서 무관).
/// 짧은 영어(ai)·한 글자(롤)는 낱말 첫머리에서만: "email"의 ai, "컨트롤"의 롤은 아님
bool literalMatch(String text, SearchDoc d) => literalLevel(text, d) == 2;

/// 2: 글자 그대로, 1: 맞춤법이 조금 다름("엔트로픽"=앤트로픽), 0: 없음
int literalLevel(String text, SearchDoc d) => _levelFuzzy(_words(text), _bodyWords(d), bigrams(text), _headGrams(d));

/// 글자 그대로는 아니어도 검색어의 글자 조각이 낱말 하나 안에 거의 다 들어 있으면 1
/// ("heart 2 heart" → @hearts2hearts: 띄어쓰기·복수형·기호만 다름, 11-30). 짧은 검색어는 우연히 겹쳐서 조각 [fuzzyMinGrams]개부터.
/// 제목 전체에서 겹침을 세면 흔한 조각만으로 걸렸음(백업 1만 제목: "the land"에 영어 제목 26개) → 낱말 하나 안에서만
const fuzzyMinGrams = 5;
const fuzzyMinOverlap = 0.8;
int _levelFuzzy(List<String> words, List<String> body, Set<String> qGrams, Set<String> head) {
  final lv = _level(words, body);
  if (lv > 0 || qGrams.length < fuzzyMinGrams) return lv;
  final need = (qGrams.length * fuzzyMinOverlap).ceil();
  if (qGrams.where(head.contains).length < need) return 0; // 빠른 거르기
  final found = <String>{};
  for (final b in body) {
    if (b.length < 4) continue;
    found.clear();
    for (var i = 0; i + 2 <= b.length; i++) {
      final g = b.substring(i, i + 2);
      if (qGrams.contains(g)) found.add(g);
    }
    if (found.length >= need) return 1;
  }
  return 0;
}

List<String> _bodyWords(SearchDoc d) {
  final sum = d.summary;
  return _words([
    d.title,
    d.author ?? '',
    d.domain ?? '',
    if (sum != null && videoLength(sum) == null) sum,
  ].join(' '));
}

int _level(List<String> words, List<String> body) {
  if (words.isEmpty) return 0;
  bool has(String w) => w.length == 1 || (w.length <= 3 && _latin.hasMatch(w))
      ? body.any((b) => b.startsWith(w))
      : body.any((b) => b.contains(w));
  if (words.every(has)) return 2;
  // 띄어쓰기만 다른 경우 ("리그오브레전드" = "리그 오브 레전드")
  final q = words.join();
  if (q.length >= 4 && body.join().contains(q)) return 2;
  return words.every((w) => has(w) || body.any((b) => _near(w, b))) ? 1 : 0;
}

const _sameSound = {3: 7, 1: 5, 10: 15, 11: 15}; // 중성: ㅒ=ㅖ, ㅐ=ㅔ, ㅙ·ㅚ=ㅞ

List<int>? _jamo(String s) {
  final out = <int>[];
  for (final c in s.codeUnits) {
    final k = c - 0xAC00;
    if (k < 0 || k >= 11172) return null;
    final v = k ~/ 28 % 21;
    out.addAll([k ~/ 588, _sameSound[v] ?? v, k % 28]);
  }
  return out;
}

/// 한글 낱말 [w]가 [b] 안에 소리 같은 말로 있는지(2글자부터, "찌게"→김치찌개).
/// 첫머리에서는 4글자부터 자모 하나 차이까지("앤스로픽"=앤트로픽).
/// 짧은 말은 자모 하나에 뜻이 바뀌어서(강아지/송아지) 소리 같은 것만
bool _near(String w, String b) {
  if (w.length < 2 || b.length < w.length) return false;
  final x = _jamo(w);
  if (x == null) return false;
  for (var at = 0; at + w.length <= b.length; at++) {
    final y = _jamo(b.substring(at, at + w.length));
    if (y == null) continue;
    var diff = 0;
    for (var i = 0; i < x.length; i++) {
      if (x[i] != y[i]) diff++;
    }
    if (diff <= (at == 0 && w.length >= 4 ? 1 : 0)) return true;
  }
  return false;
}

final _latin = RegExp(r'^[0-9a-z]+$');
List<String> _words(String s) => s.toLowerCase().split(_nonWord).where((w) => w.isNotEmpty).toList();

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
    if (prev == null || d.id > prev.doc.id) {
      best[d.title] = Scored(d, s, literal: mode == RankMode.hybridWeak ? literalLevel(queryText, d) : 0);
    }
  }
  final out = best.values.toList()..sort(_byLiteral);
  return out.take(limit).toList();
}

/// 검색 한 번(원래 검색어 + 넓힌 말들)이 같이 쓰는 문서별 준비물: 평균 뺀 벡터, 글자 조각, 낱말.
/// 전엔 검색어마다 문서 전체에서 다시 만들었음 (11-29, 문서 11,326개 PC: 검색어 하나 0.47초, 넓힌 말 6개면 +2.7초)
class PreparedDocs {
  final List<SearchDoc> docs; // 벡터는 뺀 것 (메모리)
  final List<Float32List> vecs;
  final List<Set<String>> head;
  final List<Set<String>?> summary;
  final List<List<String>> words;
  final List<bool> weak;
  final Float64List mean;
  PreparedDocs._(this.docs, this.vecs, this.head, this.summary, this.words, this.weak, this.mean);
  int get length => docs.length;
}

PreparedDocs prepareDocs(List<SearchDoc> docs, {Float64List? mean}) {
  final m = mean ?? docMean(docs);
  return PreparedDocs._(
    [for (final d in docs) SearchDoc(d.id, d.title, d.author, d.domain, const [], summary: d.summary)],
    [for (final d in docs) Float32List.fromList(_minus(d.vec, m))],
    [for (final d in docs) _headGrams(d)],
    [for (final d in docs) _summaryGrams(d)],
    [for (final d in docs) _bodyWords(d)],
    [for (final d in docs) isWeakTitle(d.title, d.domain)],
    m,
  );
}

/// [rankDocs]의 hybridWeak와 같은 순위 (준비물을 재사용)
List<Scored> rankPrepared(List<double> query, String queryText, PreparedDocs p, {int limit = 20}) {
  if (p.length == 0) return [];
  final q = _minus(query, p.mean);
  final qb = bigrams(queryText);
  final qw = _words(queryText);
  final best = <String, Scored>{};
  for (var i = 0; i < p.length; i++) {
    final d = p.docs[i];
    final prev = best[d.title];
    if (prev != null && d.id <= prev.doc.id) continue; // 같은 제목은 최근 행 하나만
    var s = dot(q, p.vecs[i]) + lexWeight * _overlap(qb, p.head[i], p.summary[i]);
    if (p.weak[i]) s -= weakPenalty;
    best[d.title] = Scored(d, s, literal: _levelFuzzy(qw, p.words[i], qb, p.head[i]));
  }
  final out = best.values.toList()..sort(_byLiteral);
  return out.take(limit).toList();
}

/// 원래 검색어 결과에 넓힌 검색어 결과를 합침: 같은 제목은 높은 점수. 넓힌 쪽은 [weight]배라 원래 말로 맞은 것이 앞섬.
List<Scored> mergeRanked(List<Scored> base, List<List<Scored>> expanded, {double weight = 0.85, int limit = 20}) {
  final best = {for (final s in base) s.doc.title: s};
  for (final s in expanded.expand((l) => l)) {
    final score = s.score > 0 ? s.score * weight : s.score;
    final prev = best[s.doc.title];
    best[s.doc.title] = Scored(
      s.doc,
      prev == null ? score : math.max(prev.score, score),
      literal: math.max(prev?.literal ?? 0, s.literal == 2 ? 1 : 0),
    );
  }
  final out = best.values.toList()..sort(_byLiteral);
  return out.take(limit).toList();
}
