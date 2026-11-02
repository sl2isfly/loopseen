import 'dart:typed_data';

import 'default_means.dart';
import 'vectors.dart';

/// 작업 묶기 (기기 안, 순수 함수). 설정값은 2026-10-30 실데이터 실험(CLAUDE.md)에서 고름:
/// 처음 0.25/작성자 0.10 → 손으로 단 정답 200개 기준 정밀도 63%·재현율 18%, 작성자 0.30 → 85%·33%,
/// 검색용 벡터로 바꾸고 기준 0.22 → 93%·33% (검색용 벡터는 유사도가 전체적으로 낮아서 기준도 낮춤, 0.20~0.25는 거의 같음).
class ClusterConfig {
  final double threshold;
  final double bonusAuthor; // 같은 작성자·채널
  final double bonusDomain; // 같은 사이트
  // 약한 제목(도메인만인 "velog.io", 디시 목록 "m.dcinside.com/board/x" 등)이 같은 사이트 글과 이어지게 더 줌.
  // 약한 제목은 뜻 점수가 0이라 사이트 0.10 + 시간 0.05로는 기준 0.22에 못 미쳐 늘 혼자였음 (11-02 검증).
  // 강한 제목끼리는 안 받으므로 같은 사이트의 다른 주제 글이 이걸로 붙지는 않음 (average-link라 목록 하나로 사슬도 안 생김)
  final double bonusWeakSite;
  final double bonusTime; // 같은 앱에서 timeWindow 안
  final Duration timeWindow;
  final int minMeanSamples; // 기본 평균이 없을 때(차원이 다른 테스트 벡터 등): 이보다 제목이 적은 언어는 평균을 안 뺌
  // 기본 평균(백업 실데이터)을 제목 [priorSamples]개 분량으로 섞음. 기록을 막 지운 뒤 제목이 몇 개뿐이면
  // 평균을 못 빼서 유사도가 다 높게 나와 전부 한 작업이 됐음 (11-02 S25: 제주·Flutter·찌개 18개가 한 묶음)
  final List<double>? priorKo, priorOther;
  final int priorSamples;

  const ClusterConfig({
    this.threshold = 0.22,
    this.bonusAuthor = 0.30, // 한 계정·채널을 몰아 본 것(웹툰 계정 등)이 뜻 비교만으론 여러 조각으로 갈라졌음
    this.bonusDomain = 0.10,
    this.bonusWeakSite = 0.13, // 합 0.23: 기준 0.22와 딱 같으면 Float32 표에서 0.2199…로 내려가 경계에서 갈림
    this.bonusTime = 0.05,
    this.timeWindow = const Duration(minutes: 30),
    this.minMeanSamples = 50,
    this.priorKo = defaultMeanKo,
    this.priorOther = defaultMeanOther,
    this.priorSamples = 50,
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
    final prior = lang ? cfg.priorKo : cfg.priorOther;
    final k = (prior != null && prior.length == dim) ? cfg.priorSamples : 0;
    if (k == 0 && basis.length < cfg.minMeanSamples) continue;
    final mean = Float64List(dim);
    for (final i in basis) {
      final v = items[i].vec;
      for (var d = 0; d < dim; d++) {
        mean[d] += v[d];
      }
    }
    for (var d = 0; d < dim; d++) {
      mean[d] = (mean[d] + (k > 0 ? k * prior![d] : 0)) / (basis.length + k);
    }
    for (final i in idx) {
      final v = items[i].vec;
      centered[i] = normalize([for (var d = 0; d < dim; d++) v[d] - mean[d]]);
    }
  }

  // 쌍 비교가 n²번이라 안쪽에서 쓰는 값은 미리 숫자로 (문자열 비교·DateTime 계산이 시간 대부분이었음)
  final vecs = [for (final v in centered) _simd(v)];
  int code(Map<String, int> m, String? s) => (s == null || s.isEmpty) ? -1 : m.putIfAbsent(s, () => m.length);
  final authors = <String, int>{}, sites = <String, int>{}, pkgs = <String, int>{};
  final author = Int32List.fromList([for (final it in items) code(authors, it.author)]);
  final site = Int32List.fromList([for (final it in items) code(sites, siteOf(it.domain))]);
  final pkg = Int32List.fromList([for (final it in items) code(pkgs, it.pkg)]);
  final at = [for (final it in items) it.first.millisecondsSinceEpoch];
  final windowMs = cfg.timeWindow.inMilliseconds;
  double sim(int i, int j) {
    var v = (weak[i] || weak[j]) ? 0.0 : _dot(vecs[i], vecs[j]);
    if (author[i] >= 0 && author[i] == author[j]) v += cfg.bonusAuthor;
    if (site[i] >= 0 && site[i] == site[j]) v += (weak[i] || weak[j]) ? cfg.bonusDomain + cfg.bonusWeakSite : cfg.bonusDomain;
    if (pkg[i] == pkg[j] && (at[i] - at[j]).abs() <= windowMs) v += cfg.bonusTime;
    return v;
  }

  // 위 삼각형만 Float32로: 2393개 11MB (전엔 n×n Float64 46MB, 14일 치 수천 개면 수백 MB)
  final tri = _Tri(n);
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      tri.set(i, j, sim(i, j));
    }
  }
  return _averageLink(tri, n, cfg.threshold);
}

/// 대칭 행렬의 위 삼각형 (대각선 제외)
class _Tri {
  final int n;
  final Float32List v;
  _Tri(this.n) : v = Float32List(n * (n - 1) ~/ 2);
  int _at(int i, int j) => i < j ? i * (2 * n - i - 1) ~/ 2 + j - i - 1 : j * (2 * n - j - 1) ~/ 2 + i - j - 1;
  double get(int i, int j) => v[_at(i, j)];
  void set(int i, int j, double x) => v[_at(i, j)] = x;
}

// 4개씩 한 번에 곱함 (SIMD). 쌍 비교 시간의 대부분이 내적이었음
Float32x4List _simd(List<double> v) {
  final f = Float32List(((v.length + 3) ~/ 4) * 4)..setAll(0, v);
  return Float32x4List.view(f.buffer);
}

double _dot(Float32x4List a, Float32x4List b) {
  var acc = Float32x4.zero();
  for (var d = 0; d < a.length; d++) {
    acc += a[d] * b[d];
  }
  return acc.x + acc.y + acc.z + acc.w;
}

// average-link 병합 (Lance-Williams), 최근접 이웃 사슬(NN-chain)로 O(n²).
// 전엔 매번 전체에서 가장 가까운 쌍을 찾는 O(n³)라 실데이터 2393개에 5초 넘게 걸렸음 (11-02).
// average-link는 합칠수록 유사도가 커지지 않아서, 서로 가장 가까운 짝부터 합쳐도 결과가 같음.
// 가장 가까운 상대도 기준 미만인 묶음은 앞으로도 기준을 넘을 수 없으니 그대로 확정.
List<List<int>> _averageLink(_Tri s, int n, double threshold) {
  final active = List<bool>.filled(n, true); // 아직 합쳐질 수 있는 묶음
  final alive = List<bool>.filled(n, true); // 결과에 남는 묶음 (다른 묶음에 합쳐지면 false)
  final size = List<int>.filled(n, 1);
  final members = List<List<int>>.generate(n, (i) => [i]);
  final chain = <int>[];
  var next = 0;
  while (true) {
    if (chain.isEmpty) {
      while (next < n && !active[next]) {
        next++;
      }
      if (next == n) break;
      chain.add(next);
    }
    final a = chain.last;
    final prev = chain.length >= 2 ? chain[chain.length - 2] : -1;
    var best = double.negativeInfinity;
    var b = -1;
    for (var k = 0; k < n; k++) {
      if (k == a || !active[k]) continue;
      final v = s.get(a, k);
      // 같으면 사슬 바로 아래 것을 골라야 사슬이 돌지 않음
      if (v > best || (v == best && k == prev)) {
        best = v;
        b = k;
      }
    }
    if (b < 0 || best < threshold) {
      active[a] = false;
      chain.removeLast();
      continue;
    }
    if (b != prev) {
      chain.add(b);
      continue;
    }
    // a와 b가 서로 가장 가까움 → 합침 (작은 번호 쪽으로)
    chain.removeLast();
    chain.removeLast();
    final keep = a < b ? a : b, gone = a < b ? b : a;
    final sk = size[keep], sg = size[gone];
    for (var k = 0; k < n; k++) {
      if (!active[k] || k == keep || k == gone) continue;
      s.set(keep, k, (s.get(keep, k) * sk + s.get(gone, k) * sg) / (sk + sg));
    }
    size[keep] = sk + sg;
    active[gone] = false;
    alive[gone] = false;
    members[keep].addAll(members[gone]);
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
