import 'dart:typed_data';

import 'vectors.dart';

/// 작업 묶기 (기기 안, 순수 함수). 설정값은 2026-10-30 실데이터 실험(CLAUDE.md)에서 고름:
/// 처음 0.25/작성자 0.10 → 손으로 단 정답 200개 기준 정밀도 63%·재현율 18%, 작성자 0.30 → 85%·33%,
/// 검색용 벡터로 바꾸고 기준 0.22 → 93%·33% (검색용 벡터는 유사도가 전체적으로 낮아서 기준도 낮춤, 0.20~0.25는 거의 같음).
class ClusterConfig {
  final double threshold;
  final double bonusAuthor; // 같은 작성자·채널
  final double bonusDomain; // 같은 사이트
  final double bonusTime; // 같은 앱에서 timeWindow 안
  final Duration timeWindow;
  final int minMeanSamples; // 이보다 제목이 적은 언어는 평균을 안 뺌 (평균이 불안정)

  const ClusterConfig({
    this.threshold = 0.22,
    this.bonusAuthor = 0.30, // 한 계정·채널을 몰아 본 것(웹툰 계정 등)이 뜻 비교만으론 여러 조각으로 갈라졌음
    this.bonusDomain = 0.10,
    this.bonusTime = 0.05,
    this.timeWindow = const Duration(minutes: 30),
    this.minMeanSamples = 50,
  });
}

/// 묶기 입력 한 줄 = 서로 다른 제목 하나. 같은 제목을 여러 번 본 행들은 [ids]로 함께 들고 다님.
class ClusterItem {
  final List<int> ids;
  final DateTime first;
  final String pkg;
  final String title;
  final String? author;
  final String? domain;
  final List<double> vec; // 정규화된 clustering 벡터
  final List<DateTime> seen; // ids와 같은 순서로 본 시각들
  String? summary; // 가장 최근 행의 요약 (유튜브는 "11분 5초 중 8분 55초")

  ClusterItem({
    required this.ids,
    required this.first,
    required this.pkg,
    required this.title,
    this.author,
    this.domain,
    required this.vec,
    List<DateTime>? seen,
    this.summary,
  }) : seen = seen ?? [first];

  DateTime get last => seen.reduce((a, b) => a.isAfter(b) ? a : b);
}

final _letters = RegExp(r'[가-힣A-Za-z0-9]');
// "좋아요 413개. 조회수 2만회…", "동영상 282개", "구독자 3.38만명 • …" — 유튜브 규칙 고치기 전에 제목으로 저장된 통계 줄
final _statsRe = RegExp(r'^(좋아요|동영상|구독자|조회수) [\d.,천만억]+[개명회]');
final _hangul = RegExp(r'[가-힣]');
final _word = RegExp(r'\w', unicode: true);

/// 뜻 비교에 쓰기엔 약한 제목: 임시 제목("X 게시물/릴스"), 도메인만인 제목("velog.io", "bbc.com/tech"),
/// 글자 5개 미만("난", "아니 근데"). 실험에서 이것들끼리 뭉쳐서 큰 쓰레기 묶음이 됐음 → 규칙 신호로만 이어 붙임.
/// 길이 기준은 SNS 캡션·영상 제목에만. 웹 문서는 "잉어"·"붕어"처럼 짧아도 문서 이름이라 뜻이 분명함 (10-30 실기기:
/// 위키 물고기 문서들이 서로 안 묶였음).
bool isWeakTitle(String title, String? domain) {
  if (title.endsWith(' 게시물') || title.endsWith(' 릴스')) return true;
  if (_statsRe.hasMatch(title)) return true; // 규칙 고치기 전에 들어간 유튜브 통계 줄 (10-28 데이터)
  final web = domain != null && domain.isNotEmpty;
  if (web && (title == domain || title.startsWith('$domain/'))) return true;
  return !web && _letters.allMatches(title).length < 5;
}

/// 같은 사이트 판정용: "m.flyasiana.com"과 "flyasiana.com"은 같은 사이트 (10-30 실데이터에서 아시아나가 갈라졌음)
String siteOf(String? domain) => (domain ?? '').replaceFirst(RegExp(r'^(m|www|mobile)\.'), '');

/// 한글 제목인지 (언어별로 평균을 따로 빼야 영어 제목끼리만 뭉치는 걸 막음)
bool isKorean(String title) {
  final h = _hangul.allMatches(title).length;
  final w = _word.allMatches(title).length;
  return h >= 2 && h >= w * 0.3;
}

/// 묶음 목록 (각 묶음은 items의 인덱스). 한 개짜리 묶음도 포함.
List<List<int>> clusterTasks(List<ClusterItem> items, {ClusterConfig cfg = const ClusterConfig()}) {
  final n = items.length;
  if (n == 0) return [];
  final dim = items.first.vec.length;
  final weak = [for (final it in items) isWeakTitle(it.title, it.domain)];
  final ko = [for (final it in items) isKorean(it.title)];

  // 언어별 평균 빼기 (약한 제목은 평균 계산에서 뺌)
  final centered = List<List<double>>.generate(n, (i) => items[i].vec);
  for (final lang in [true, false]) {
    final idx = [for (var i = 0; i < n; i++) if (ko[i] == lang) i];
    final basis = [for (final i in idx) if (!weak[i]) i];
    if (basis.length < cfg.minMeanSamples) continue;
    final mean = Float64List(dim);
    for (final i in basis) {
      final v = items[i].vec;
      for (var d = 0; d < dim; d++) {
        mean[d] += v[d];
      }
    }
    for (var d = 0; d < dim; d++) {
      mean[d] /= basis.length;
    }
    for (final i in idx) {
      final v = items[i].vec;
      centered[i] = normalize([for (var d = 0; d < dim; d++) v[d] - mean[d]]);
    }
  }

  final site = [for (final it in items) siteOf(it.domain)];
  final windowSec = cfg.timeWindow.inSeconds;
  final s = Float64List(n * n);
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      var v = (weak[i] || weak[j]) ? 0.0 : dot(centered[i], centered[j]);
      final a = items[i], b = items[j];
      if (a.author != null && a.author!.isNotEmpty && a.author == b.author) v += cfg.bonusAuthor;
      if (site[i].isNotEmpty && site[i] == site[j]) v += cfg.bonusDomain;
      if (a.pkg == b.pkg && a.first.difference(b.first).inSeconds.abs() <= windowSec) v += cfg.bonusTime;
      s[i * n + j] = v;
      s[j * n + i] = v;
    }
  }
  return _averageLink(s, n, cfg.threshold);
}

// average-link 병합 (Lance-Williams). n이 수백 개라 단순 O(n³)로 충분 (실험 541개).
List<List<int>> _averageLink(Float64List s, int n, double threshold) {
  final alive = List<bool>.filled(n, true);
  final size = List<int>.filled(n, 1);
  final members = List<List<int>>.generate(n, (i) => [i]);
  while (true) {
    var best = double.negativeInfinity;
    var bi = -1, bj = -1;
    for (var i = 0; i < n; i++) {
      if (!alive[i]) continue;
      final row = i * n;
      for (var j = i + 1; j < n; j++) {
        if (alive[j] && s[row + j] > best) {
          best = s[row + j];
          bi = i;
          bj = j;
        }
      }
    }
    if (bi < 0 || best < threshold) break;
    final si = size[bi], sj = size[bj];
    for (var k = 0; k < n; k++) {
      if (!alive[k] || k == bi || k == bj) continue;
      final v = (s[bi * n + k] * si + s[bj * n + k] * sj) / (si + sj);
      s[bi * n + k] = v;
      s[k * n + bi] = v;
    }
    size[bi] = si + sj;
    alive[bj] = false;
    members[bi].addAll(members[bj]);
  }
  return [for (var i = 0; i < n; i++) if (alive[i]) members[i]];
}

/// 묶음의 대표 제목: 약하지 않은 제목 중 묶음 안 다른 제목들과 가장 가까운 것 (없으면 가장 먼저 본 것)
int representative(List<ClusterItem> items, List<int> group) {
  final strong = [for (final i in group) if (!isWeakTitle(items[i].title, items[i].domain)) i];
  if (strong.length <= 2) {
    final pool = strong.isEmpty ? group : strong;
    return pool.reduce((a, b) => items[a].first.isBefore(items[b].first) ? a : b);
  }
  var best = strong.first;
  var bestScore = double.negativeInfinity;
  for (final i in strong) {
    var sum = 0.0;
    for (final j in strong) {
      if (i != j) sum += dot(items[i].vec, items[j].vec);
    }
    if (sum > bestScore) {
      bestScore = sum;
      best = i;
    }
  }
  return best;
}
