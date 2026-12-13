import 'dart:math';
import 'dart:typed_data';

import 'default_means.dart';
import 'title_clean.dart';
import 'unfinished.dart' show itemIntent;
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
  // 같은 사이트 가산은 본 기간이 이만큼 안에 붙어 있을 때만 (11-09: 나무위키 "모과·문동균·오즈·우도·장용원"이
  // 11-02~11-08에 따로 본 건데 사이트 가산 0.10만으로 한 작업이 됐음)
  final Duration siteWindow;
  final double bonusTime; // 피드: 같은 앱에서 timeWindow 안
  final Duration timeWindow;
  // 찾아본 것: 같은 세션(사이 [sessionGap] 넘게 안 비고 이어서 찾아본 것)이면 [bonusSession], 두 세션 넘게 같이 나오면 [bonusRevisit] 더
  final double bonusSession;
  final double bonusRevisit;
  final Duration sessionGap;
  // 찾아본 것 중 짧은 명사 하나인 웹 제목("우도", "문동균")끼리는 같은 세션일 때만 뜻 점수를 씀 (11-09: 따로 본
  // 인물·지명 위키 문서가 뜻 점수 0.1~0.4로 한 작업이 됐음. 짧은 명사끼리는 모델이 관계를 잘 못 가림)
  final bool shortNounSession;
  final bool splitIntent; // false: 피드·찾아본 것을 한데 묶음 (11-09 전 방식, 측정 도구 비교용)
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
    this.siteWindow = const Duration(hours: 24),
    this.bonusTime = 0.05,
    this.timeWindow = const Duration(minutes: 30),
    this.bonusSession = 0.15,
    this.bonusRevisit = 0.10,
    this.sessionGap = const Duration(minutes: 30),
    this.shortNounSession = true,
    this.splitIntent = true,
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
  // seen과 같은 순서로, 그 화면을 마지막으로 본 시각 (captures.seen_until). 모르는 행(11-29 전, 가져온 옛 기록)은 null
  final List<DateTime?> until;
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
    List<DateTime?>? until,
    this.summary,
  })  : seen = seen ?? [first],
        until = until ?? List<DateTime?>.filled((seen ?? [first]).length, null, growable: true);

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

/// 짧은 명사 하나인 웹 제목: 띄어쓰기 없고 글자 8개 이하 ("우도", "문동균", "Kotlin"). 약한 제목은 아님
bool isShortNoun(String title, String? domain) =>
    domain != null && domain.isNotEmpty && !title.trim().contains(RegExp(r'\s')) && _letters.allMatches(title).length <= 8;

/// 같은 사이트 판정용: "m.flyasiana.com"과 "flyasiana.com"은 같은 사이트 (10-30 실데이터에서 아시아나가 갈라졌음)
String siteOf(String? domain) => (domain ?? '').replaceFirst(RegExp(r'^(m|www|mobile)\.'), '');

/// 한글 제목인지 (언어별로 평균을 따로 빼야 영어 제목끼리만 뭉치는 걸 막음)
bool isKorean(String title) {
  final h = _hangul.allMatches(title).length;
  final w = _word.allMatches(title).length;
  return h >= 2 && h >= w * 0.3;
}

/// 언어별(한글 / 그 외) 평균 벡터. null이면 그 언어는 평균을 안 뺌
class ClusterMeans {
  final Float64List? ko, other;
  const ClusterMeans(this.ko, this.other);
}

/// 약한 제목을 뺀 평균에 기본 평균을 섞음. 묶기를 나눠 돌릴 때(찾아본 것 먼저, 피드는 나중에) 평균은 전체 기록으로
/// 한 번만 구해서 같이 씀 → 나눠 돌려도 한 번에 돌린 것과 결과가 같음
ClusterMeans clusterMeans(List<ClusterItem> items, {ClusterConfig cfg = const ClusterConfig()}) {
  if (items.isEmpty) return const ClusterMeans(null, null);
  final dim = items.first.vec.length;
  Float64List? of(bool lang) {
    final prior = lang ? cfg.priorKo : cfg.priorOther;
    final k = (prior != null && prior.length == dim) ? cfg.priorSamples : 0;
    final mean = Float64List(dim);
    var n = 0;
    for (final it in items) {
      if (isKorean(it.title) != lang || isWeakTitle(it.title, it.domain)) continue;
      final v = it.vec;
      for (var d = 0; d < dim; d++) {
        mean[d] += v[d];
      }
      n++;
    }
    if (k == 0 && n < cfg.minMeanSamples) return null;
    for (var d = 0; d < dim; d++) {
      mean[d] = (mean[d] + (k > 0 ? k * prior![d] : 0)) / (n + k);
    }
    return mean;
  }

  return ClusterMeans(of(true), of(false));
}

/// 묶음 목록 (각 묶음은 items의 인덱스). 한 개짜리 묶음도 포함.
/// [means]: 미리 구한 평균(없으면 [items]로 구함). [only]: true면 찾아본 것만, false면 피드만 묶음(나머지는 결과에 없음)
List<List<int>> clusterTasks(List<ClusterItem> items,
    {ClusterConfig cfg = const ClusterConfig(), ClusterMeans? means, bool? only}) {
  final n = items.length;
  if (n == 0) return [];
  final dim = items.first.vec.length;
  final weak = [for (final it in items) isWeakTitle(it.title, it.domain)];
  final m = means ?? clusterMeans(items, cfg: cfg);
  // 피드(쇼츠·릴스·인스타)와 찾아본 것(웹 문서·긴 영상)은 따로 묶고 서로 안 섞음 (11-09 실데이터: 쇼츠 1200여 개가
  // 찾아본 것 120여 개를 뜻 비교로 빨아들여 작업이 다 피드 덩어리가 됐음)
  final delib = [for (final it in items) cfg.splitIntent && deliberate(it)];

  // 언어별 평균 빼기 (묶을 쪽만 계산)
  final none = Float32x4List(0);
  final vecs = List<Float32x4List>.filled(n, none);
  for (var i = 0; i < n; i++) {
    if (only != null && delib[i] != only) continue;
    final v = items[i].vec;
    final mean = isKorean(items[i].title) ? m.ko : m.other;
    vecs[i] = _simd(mean == null || mean.length != dim ? v : normalize([for (var d = 0; d < dim; d++) v[d] - mean[d]]));
  }

  final out = <List<int>>[];
  for (final part in [false, true]) {
    if (only != null && part != only) continue;
    final idx = [for (var i = 0; i < n; i++) if (delib[i] == part) i];
    if (idx.isEmpty) continue;
    for (final g in _clusterPart(items, idx, vecs, weak, cfg, part)) {
      out.add([for (final k in g) idx[k]]);
    }
  }
  return out;
}

/// 찾아본 것인지: 웹 문서·카톡 링크·2분 넘는 유튜브 영상 (unfinished.dart의 의도 1과 같은 기준)
bool deliberate(ClusterItem i) => itemIntent(i) >= 1;

/// 찾아본 것의 세션: 찾아본 것을 본 시각들을 줄 세워 [gap]보다 오래 비면 새 세션. 항목마다 들어간 세션 번호들
List<Set<int>> _sessions(List<ClusterItem> items, Duration gap) {
  final views = <(int, int)>[
    for (var k = 0; k < items.length; k++)
      for (final t in items[k].seen) (t.millisecondsSinceEpoch, k),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  final out = List.generate(items.length, (_) => <int>{});
  var session = 0;
  for (var v = 0; v < views.length; v++) {
    if (v > 0 && views[v].$1 - views[v - 1].$1 > gap.inMilliseconds) session++;
    out[views[v].$2].add(session);
  }
  return out;
}

List<List<int>> _clusterPart(List<ClusterItem> all, List<int> idx, List<Float32x4List> allVecs, List<bool> allWeak,
    ClusterConfig cfg, bool delib) {
  final n = idx.length;
  final items = [for (final i in idx) all[i]];
  final vecs = [for (final i in idx) allVecs[i]];
  final weak = [for (final i in idx) allWeak[i]];
  // 쌍 비교가 n²번이라 안쪽에서 쓰는 값은 미리 숫자로 (문자열 비교·DateTime 계산이 시간 대부분이었음)
  int code(Map<String, int> m, String? s) => (s == null || s.isEmpty) ? -1 : m.putIfAbsent(s, () => m.length);
  final authors = <String, int>{}, sites = <String, int>{}, pkgs = <String, int>{};
  final author = Int32List.fromList([for (final it in items) code(authors, it.author)]);
  final site = Int32List.fromList([for (final it in items) code(sites, siteOf(it.domain))]);
  final pkg = Int32List.fromList([for (final it in items) code(pkgs, it.pkg)]);
  final at = [for (final it in items) it.first.millisecondsSinceEpoch];
  final lastAt = [for (final it in items) it.last.millisecondsSinceEpoch];
  final siteMs = cfg.siteWindow.inMilliseconds;
  // 두 항목을 본 기간 [처음, 마지막] 사이 빈 시간 (겹치면 0)
  int gap(int i, int j) => max(0, max(at[i], at[j]) - min(lastAt[i], lastAt[j]));
  final windowMs = cfg.timeWindow.inMilliseconds;
  final sess = delib ? _sessions(items, cfg.sessionGap) : const <Set<int>>[];
  final short = [for (final it in items) delib && cfg.shortNounSession && isShortNoun(it.title, it.domain)];
  double sim(int i, int j) {
    final shared = delib ? sess[i].where(sess[j].contains).length : 0;
    final meaning = !(weak[i] || weak[j]) && !(short[i] && short[j] && shared == 0);
    var v = meaning ? _dot(vecs[i], vecs[j]) : 0.0;
    if (author[i] >= 0 && author[i] == author[j]) v += cfg.bonusAuthor;
    if (site[i] >= 0 && site[i] == site[j] && gap(i, j) <= siteMs) v += (weak[i] || weak[j]) ? cfg.bonusDomain + cfg.bonusWeakSite : cfg.bonusDomain;
    if (delib) {
      // 한 번에 이어서 찾아본 것(세션)은 앱이 달라도 같은 일일 가능성이 큼, 여러 세션에 같이 나오면 더
      if (shared >= 1) v += cfg.bonusSession;
      if (shared >= 2) v += cfg.bonusRevisit;
    } else if (pkg[i] == pkg[j] && (at[i] - at[j]).abs() <= windowMs) {
      v += cfg.bonusTime;
    }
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

/// DB 행(시간순: id, ts, pkg, title, author, domain, summary, vec) → 묶기 입력. 앱(task_service)과 측정 도구가 같이 씀
List<ClusterItem> buildClusterItems(List<Map<String, Object?>> rows, List<double> Function(Map<String, Object?> r) vecOf) {
  // 같은 제목은 한 묶기 단위로 (쇼츠 다시 보기 등). 해시태그·보이지 않는 글자를 뗀 제목으로 비교
  final byTitle = <String, ClusterItem>{};
  for (final r in rows) {
    final title = cleanTitle(r['title'] as String);
    final ts = DateTime.fromMillisecondsSinceEpoch(r['ts'] as int);
    final su = r['seen_until'] as int?;
    final until = su == null ? null : DateTime.fromMillisecondsSinceEpoch(su);
    final hit = byTitle[title];
    if (hit != null) {
      hit.ids.add(r['id'] as int);
      hit.seen.add(ts);
      hit.until.add(until);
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
      vec: vecOf(r),
      seen: [ts],
      until: [until],
      summary: r['summary'] as String?,
    );
  }
  return mergeTruncated(byTitle.values.toList());
}

/// 작업에서 뺀 행([off])이 하나라도 든 항목은 묶기에서 뺌. 같은 제목을 다시 봐서 새 행이 생겨도
/// 한 항목으로 합쳐져 있으니 빠진 채로 남음(행만 거르면 새 행 때문에 슬그머니 작업에 돌아옴)
List<ClusterItem> dropDetached(List<ClusterItem> items, Set<int> off) =>
    off.isEmpty ? items : [for (final i in items) if (!i.ids.any(off.contains)) i];

/// 화면 폭에 잘린 인스타 캡션("07:20 — rolled out a new path. take i")을 같은 작성자의 전체 캡션에 합침
/// (11-09 실데이터: 한 게시물이 잘린 길이마다 다른 제목으로 3~4개씩 들어가 있었음)
List<ClusterItem> mergeTruncated(List<ClusterItem> items) {
  final byAuthor = <String, List<ClusterItem>>{};
  for (final i in items) {
    final a = i.author;
    if (a != null && a.isNotEmpty) (byAuthor[a] ??= []).add(i);
  }
  final gone = <ClusterItem>{};
  final replaced = <ClusterItem, ClusterItem>{};
  for (final list in byAuthor.values) {
    if (list.length < 2) continue;
    list.sort((a, b) => b.title.length.compareTo(a.title.length)); // 긴 것부터
    for (var s = list.length - 1; s > 0; s--) {
      final short = replaced[list[s]] ?? list[s]; // 자기보다 짧은 걸 이미 합친 것일 수 있음
      for (var l = 0; l < s; l++) {
        final long = list[l];
        if (!isTruncationOf(short.title, long.title)) continue;
        final cur = replaced[long] ?? long;
        final seen = [...cur.seen, ...short.seen];
        final first = cur.first.isBefore(short.first) ? cur.first : short.first;
        final last = short.last.isAfter(cur.last);
        replaced[long] = ClusterItem(
          ids: [...cur.ids, ...short.ids], first: first, pkg: cur.pkg, title: cur.title, author: cur.author,
          domain: cur.domain, vec: cur.vec, seen: seen, until: [...cur.until, ...short.until],
          summary: last ? (short.summary ?? cur.summary) : cur.summary);
        gone.add(list[s]);
        break;
      }
    }
  }
  return [for (final i in items) if (!gone.contains(i)) replaced[i] ?? i];
}
