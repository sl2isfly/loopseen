import 'dart:typed_data';

import 'clustering.dart';
import 'search_rank.dart' show bigrams;
import 'title_clean.dart';
import 'unfinished.dart';
import 'vectors.dart';

/// 추천 (12-13, 기기 안, 순수 함수): 지금 이어보는 작업과 뜻이 가까운, **예전에 찾아본 내 기록**.
/// 작업은 최근 14일만 묶어서 그보다 오래된 건 홈에 다시 안 나옴 → 지금 하는 일과 이어지는 옛 기록을 꺼내 보여 줌.
/// 밖에서 가져오는 게 아니라(크롤링·피드 아님) 이 폰에 쌓인 기록 안에서만 고름. 서버 안 씀.
class RecommendConfig {
  // 작업 안 한 항목과의 뜻 점수(평균 뺀 벡터의 내적, 묶기와 같은 값)가 이 이상일 때만.
  // 묶기 기준(0.22, 가산 포함)보다 높게: 여기선 시간·사이트 가산이 없고, 틀린 추천이 빠진 추천보다 나쁨
  final double threshold;
  final double bonusAuthor; // 작업 안에 같은 작성자·채널이 있으면
  final double shortNounExtra; // 짧은 명사 하나인 제목("우도")은 뜻 점수를 덜 믿어서 기준을 더 높임
  final int perTask;
  // 이보다 가까우면 같은 글이 제목만 조금 다르게 저장된 것("제목 - 사이트" 등)으로 보고 뺌
  final double sameAs;
  final double meaningOnlyExtra; // 작성자·글자가 안 겹치는 추천에 더 얹는 기준
  const RecommendConfig(
      {this.threshold = 0.33,
      this.bonusAuthor = 0.08,
      this.shortNounExtra = 0.12,
      this.perTask = 3,
      this.sameAs = 0.93,
      this.meaningOnlyExtra = 0.05});
}

/// 추천 후보 한 줄 = 예전에 찾아본 제목 하나 (같은 제목은 가장 최근 행)
class RecDoc {
  final int id;
  final DateTime ts;
  final String pkg;
  final String title; // 정리한 제목
  final String? author;
  final String? domain;
  final String? summary;
  final String? url;
  final Float32List vec; // 평균 빼고 정규화한 벡터
  const RecDoc(
      {required this.id,
      required this.ts,
      required this.pkg,
      required this.title,
      this.author,
      this.domain,
      this.summary,
      this.url,
      required this.vec});
}

class Rec {
  final RecDoc doc;
  final double score;
  final ClusterItem near; // 작업 안에서 가장 가까운 항목 ("…와 관련"에 씀)
  const Rec(this.doc, this.score, this.near);
}

/// 후보로 쓸 만한 행인지: 찾아본 것(웹 문서·카톡 링크·2분 넘는 영상)이고, 약한 제목이 아니고, 다 본 영상이 아님
bool recEligible(String pkg, String title, String? domain, String? summary) =>
    soughtOut(pkg, summary) && !isWeakTitle(title, domain) && (parseProgress(summary) ?? 0) < 0.9;

/// 평균 빼고 정규화 (묶기와 같은 방식: 한글/그 외 평균을 따로)
Float32List centered(List<double> v, String title, ClusterMeans means) {
  final mean = isKorean(title) ? means.ko : means.other;
  if (mean == null || mean.length != v.length) return Float32List.fromList(normalize(v));
  return Float32List.fromList(normalize([for (var d = 0; d < v.length; d++) v[d] - mean[d]]));
}

/// DB 행(id, ts, pkg, title, author, domain, summary, url) 중 후보로 쓸 것: 정리한 제목 → 그 제목의 가장 최근 행.
/// [skip]: 지금 작업들에 이미 있는 제목(정리한 것). 벡터를 읽기 전에 이걸로 먼저 추림(옛 기록 대부분은 피드라 빠짐).
/// 행의 off가 1이면(치웠거나 작업에서 뺌) 그 제목은 다른 행이 있어도 뺌
Map<String, Map<String, Object?>> pickRecRows(List<Map<String, Object?>> rows, {Set<String> skip = const {}}) {
  final by = <String, Map<String, Object?>>{};
  final off = <String>{};
  for (final r in rows) {
    final title = cleanTitle(r['title'] as String);
    if (r['off'] == 1) off.add(title);
    if (skip.contains(title)) continue;
    final old = by[title];
    if (old == null || (r['ts'] as int) > (old['ts'] as int)) by[title] = r;
  }
  // 쓸 만한지는 그 제목의 가장 최근 행으로 판단: 예전엔 보다 말았어도 나중에 끝까지 본 영상은 빠짐
  by.removeWhere((title, r) =>
      off.contains(title) || !recEligible(r['pkg'] as String, title, r['domain'] as String?, r['summary'] as String?));
  return by;
}

/// 잘린 제목과 전체 제목처럼 한쪽이 다른 쪽의 앞부분인지 (같은 글이 두 번 저장된 것)
bool samePrefix(String a, String b, {int min = 12}) {
  String key(String s) => s.replaceAll(RegExp(r'[\s…]+'), '').replaceAll(RegExp(r'\.+$'), '').toLowerCase();
  final x = key(a), y = key(b);
  final short = x.length <= y.length ? x : y, long = identical(short, x) ? y : x;
  return short.length >= min && long.startsWith(short);
}

/// 후보 만들기. [vecOf]: 행의 벡터(없으면 null → 그 행은 뺌)
List<RecDoc> buildRecPool(
    List<Map<String, Object?>> rows, List<double>? Function(Map<String, Object?> r) vecOf, ClusterMeans means,
    {Set<String> skip = const {}}) {
  final out = <RecDoc>[];
  for (final e in pickRecRows(rows, skip: skip).entries) {
    final v = vecOf(e.value);
    if (v == null) continue;
    out.add(RecDoc(
      id: e.value['id'] as int,
      ts: DateTime.fromMillisecondsSinceEpoch(e.value['ts'] as int),
      pkg: e.value['pkg'] as String,
      title: e.key,
      author: e.value['author'] as String?,
      domain: e.value['domain'] as String?,
      summary: e.value['summary'] as String?,
      url: e.value['url'] as String?,
      vec: centered(v, e.key, means),
    ));
  }
  return out;
}

/// 두 제목의 글자 조각(2글자)이 20% 넘게 겹치는지
bool _shares(String a, String b) {
  final g = bigrams(a), h = bigrams(b);
  if (g.isEmpty || h.isEmpty) return false;
  final small = g.length <= h.length ? g : h, big = identical(small, g) ? h : g;
  return small.where(big.contains).length / small.length >= 0.2;
}

double _dot(Float32List a, Float32List b) {
  var s = 0.0;
  for (var i = 0; i < a.length; i++) {
    s += a[i] * b[i];
  }
  return s;
}

/// [task]와 가까운 후보를 점수순으로 [RecommendConfig.perTask]개까지.
/// 점수 = 작업 안 항목 중 가장 가까운 것과의 뜻 점수(+같은 작성자). 작업에 여러 주제가 섞여 있어도(주제로 합친 작업)
/// 그중 하나와 가까우면 됨 — 평균으로 하면 섞인 작업은 어떤 것과도 안 가까워짐.
/// 작업 쪽은 찾아본 것 중 약하지 않은 제목만 기준으로 씀(없으면 추천 없음).
List<Rec> recommendFor(List<ClusterItem> task, List<RecDoc> pool, ClusterMeans means,
    {RecommendConfig cfg = const RecommendConfig()}) {
  final anchors = [for (final i in task) if (deliberate(i) && !isWeakTitle(i.title, i.domain)) i];
  if (anchors.isEmpty || pool.isEmpty) return const [];
  final vecs = [for (final a in anchors) centered(a.vec, a.title, means)];
  final shortA = [for (final a in anchors) isShortNoun(a.title, a.domain)];
  final authors = {for (final a in anchors) if ((a.author ?? '').isNotEmpty) a.author!};
  final titles = {for (final i in task) i.title};
  final out = <Rec>[];
  for (final d in pool) {
    if (titles.contains(d.title) || d.vec.length != vecs.first.length) continue;
    if (task.any((i) => samePrefix(i.title, d.title))) continue; // 잘린 제목으로 한 번 더 저장된 같은 글
    final shortD = isShortNoun(d.title, d.domain);
    var best = -1.0, at = 0;
    for (var k = 0; k < vecs.length; k++) {
      // 짧은 명사끼리는 관계없어도 뜻 점수가 0.1~0.4로 나옴 (11-09) → 그 짝은 안 봄
      if (shortD && shortA[k]) continue;
      final s = _dot(d.vec, vecs[k]);
      if (s > best) {
        best = s;
        at = k;
      }
    }
    if (best < 0 || best >= cfg.sameAs) continue;
    final sameAuthor = authors.contains(d.author);
    final score = best + (sameAuthor ? cfg.bonusAuthor : 0);
    // 작성자도 글자도 안 겹치고 뜻 점수뿐이면 기준을 더 높임 (그런 추천이 맞는지는 숫자로 못 재서 조심스럽게)
    final backed = sameAuthor || _shares(d.title, anchors[at].title);
    final bar = cfg.threshold + (shortD ? cfg.shortNounExtra : 0) + (backed ? 0 : cfg.meaningOnlyExtra);
    if (score < bar) continue;
    out.add(Rec(d, score, anchors[at]));
  }
  out.sort((a, b) => b.score.compareTo(a.score));
  return out.length > cfg.perTask ? out.sublist(0, cfg.perTask) : out;
}
