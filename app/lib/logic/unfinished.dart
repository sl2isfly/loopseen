import 'clustering.dart';

/// 하다 만 일 점수 (순수 함수). 신호: 오래 봤는지, 다시 왔는지, 마지막 활동이 얼마나 지났는지, 다 본 흔적.
/// 가중치는 임의의 시작값 (CLAUDE.md: 실데이터로 튜닝할 것).
class UnfinishedConfig {
  final Duration dwellCap; // 한 화면에서 다음 화면까지가 이보다 길면 자리를 비운 것으로 봄
  final Duration sessionGap; // 이보다 떨어져 있으면 다른 방문
  final Duration fullDwell; // 이만큼 보면 '오래 봄' 만점
  final Duration hideRecent; // 최근 이 안에 본 작업은 아직 하는 중이라 숨김
  final Duration fresh; // 이 안이면 최근성 만점
  final Duration stale; // 이만큼 지나면 최근성 0
  final double threshold; // 이 점수 이상만 '하다 만 일'

  // 실제로 본 시간 (12-13). 수집기가 그 화면을 마지막으로 본 시각(seen_until)을 30초마다 적어 둠 → 그 값이 있는 행은
  // "다음 기록까지(최대 10분)" 어림 대신 잰 시간을 씀. 어림은 수집 안 하는 앱으로 나가면 10분으로 잡혀서
  // 한 번 스친 문서도 기준을 넘었음(0.35×10/15+0.25=0.48).
  // 아래 값은 실데이터로 맞춘 게 아님: 잰 시간이 든 기록이 폰에만 있어서 PC에선 못 맞춤. 폰 기록으로 다시 잡을 것.
  final bool measured; // false면 예전처럼 전부 어림 (설정의 개발용 스위치로 바로 비교)
  final Duration fullMeasured; // 잰 시간은 이만큼이면 '오래 봄' 만점 (어림은 부풀려져 있어서 fullDwell을 따로 씀)
  final Duration seenStep; // 수집기가 적는 간격. 마지막으로 적은 뒤에도 평균 절반은 더 봤다고 봄
  final Duration leaveSlack; // 마지막으로 적은 뒤 이 안에 다음 화면이 기록됐으면 그때까지 보고 있던 것으로

  const UnfinishedConfig({
    this.dwellCap = const Duration(minutes: 10),
    this.sessionGap = const Duration(minutes: 30),
    this.fullDwell = const Duration(minutes: 15),
    this.hideRecent = const Duration(minutes: 20),
    this.fresh = const Duration(hours: 24),
    this.stale = const Duration(days: 7),
    this.threshold = 0.45,
    this.measured = true,
    this.fullMeasured = const Duration(minutes: 4),
    this.seenStep = const Duration(seconds: 30),
    this.leaveSlack = const Duration(minutes: 2),
  });

  UnfinishedConfig withMeasured(bool on) => on == measured
      ? this
      : UnfinishedConfig(
          dwellCap: dwellCap,
          sessionGap: sessionGap,
          fullDwell: fullDwell,
          hideRecent: hideRecent,
          fresh: fresh,
          stale: stale,
          threshold: threshold,
          measured: on,
          fullMeasured: fullMeasured,
          seenStep: seenStep,
          leaveSlack: leaveSlack,
        );
}

class TaskSignals {
  final Duration dwell; // 이 작업 화면에 머문 시간 합 (잰 것 + 어림한 것)
  final Duration timed; // 그중 실제로 잰 시간 (seen_until이 있는 행)
  final int visits; // 30분 넘게 떨어진 방문 수
  final Set<DateTime> days; // 본 날짜들 (자정 기준)
  final DateTime last;
  final int titles; // 서로 다른 제목 수
  final double? progress; // 가장 최근 영상의 진행 비율 (0~1), 영상 아니면 null
  final double intent; // 찾아 들어간 일인지 (1) 흘려본 피드인지 (0.4)
  const TaskSignals({
    this.intent = 1,
    required this.dwell,
    this.timed = Duration.zero,
    required this.visits,
    required this.days,
    required this.last,
    required this.titles,
    this.progress,
  });

  /// 유튜브에서 90% 넘게 본 영상으로 끝났으면 다 본 것으로
  bool get finished => (progress ?? 0) >= 0.9;

  /// 5%도 안 보고 나간 영상 (열자마자 나감). 진행 시간은 보는 동안 30초마다 갱신됨 (11-02 전엔 처음 값에 멈춰 있었음)
  bool get barelyStarted => progress != null && progress! < 0.05;
}

// 찾아 들어가서 보는 앱. 쇼츠·인스타 피드는 흘려보는 것이라 '하다 만 일'로 덜 침
// (10-30 실기기: 쇼츠 30개 몰아본 묶음이 전부 하다 만 일로 떠서 95개가 됨)
const _intentApps = {'com.android.chrome', 'com.nhn.android.search', 'com.kakao.talk'};
const _youtube = 'com.google.android.youtube';

/// 찾아본 것이 나올 수 있는 앱 (유튜브는 그중 2분 넘는 영상만 — [soughtOut]이 가름)
const soughtApps = [..._intentApps, _youtube];
const feedIntent = 0.4;

/// 한 제목의 의도: 웹 문서, 2분 넘는 유튜브 영상은 1, 쇼츠·인스타는 [feedIntent]
double itemIntent(ClusterItem i) => soughtOut(i.pkg, i.summary) ? 1 : feedIntent;

/// 찾아본 것(웹·카톡 링크·2분 넘는 영상)인지, 피드에서 스친 것인지
bool soughtOut(String pkg, String? summary) =>
    _intentApps.contains(pkg) || (pkg == _youtube && (videoLength(summary) ?? 0) >= 120);

/// "11분 5초 중 8분 55초" → 665 (초)
int? videoLength(String? summary) {
  final m = summary == null ? null : _progressRe.firstMatch(summary);
  if (m == null) return null;
  return int.parse(m.group(1) ?? '0') * 3600 + int.parse(m.group(2) ?? '0') * 60 + int.parse(m.group(3)!);
}

final _progressRe = RegExp(r'^(?:(\d+)시간 )?(?:(\d+)분 )?(\d+)초 중 (?:(\d+)시간 )?(?:(\d+)분 )?(\d+)초');

/// "11분 5초 중 8분 55초" → 8:55 / 11:05. 형식이 아니면 null.
double? parseProgress(String? summary) {
  final m = summary == null ? null : _progressRe.firstMatch(summary);
  if (m == null) return null;
  int sec(int h, int mi, int s) =>
      int.parse(m.group(h) ?? '0') * 3600 + int.parse(m.group(mi) ?? '0') * 60 + int.parse(m.group(s)!);
  final total = sec(1, 2, 3), at = sec(4, 5, 6);
  return total <= 0 ? null : (at / total).clamp(0.0, 1.0);
}

/// "12분 30초 중 4분 10초" → (전체 "12분 30초", 본 곳 "4분 10초"). 형식이 아니면 null
({String total, String at})? progressParts(String? summary) {
  final m = summary == null ? null : _progressRe.firstMatch(summary);
  if (m == null) return null;
  final p = m.group(0)!.split(' 중 ');
  return p.length == 2 ? (total: p[0], at: p[1]) : null;
}

/// 영상의 남은 시간(분, 올림). 형식이 아니거나 다 봤으면 null
int? minutesLeft(String? summary) {
  final total = videoLength(summary), p = parseProgress(summary);
  if (total == null || p == null) return null;
  final left = (total * (1 - p)).round();
  return left <= 0 ? null : (left / 60).ceil();
}

/// [allTimes]: 같은 기간 모든 수집 시각(제목 없는 행 포함, 오름차순).
/// 머문 시간: 마지막으로 본 시각을 아는 행은 잰 값, 모르는 행은 다음 수집까지(최대 dwellCap)로 어림.
TaskSignals signalsFor(List<ClusterItem> items, List<DateTime> allTimes,
    {UnfinishedConfig cfg = const UnfinishedConfig()}) {
  final times = [for (final i in items) ...i.seen]..sort();
  var dwell = Duration.zero, timed = Duration.zero;
  for (final i in items) {
    for (var k = 0; k < i.seen.length; k++) {
      final t = i.seen[k];
      final u = cfg.measured && k < i.until.length ? i.until[k] : null;
      if (u != null && !u.isBefore(t)) {
        // 마지막으로 적힌 뒤 곧 다음 화면이 기록됐으면 그때까지 본 것, 아니면(수집 안 하는 앱으로 나감·화면 끔) 적힌 데까지만
        final next = _nextAfter(allTimes, u);
        final end = next != null && next.difference(u) <= cfg.leaveSlack ? next : u.add(cfg.seenStep ~/ 2);
        final d = end.difference(t);
        dwell += d;
        timed += d;
        continue;
      }
      final next = _nextAfter(allTimes, t);
      final d = next == null ? const Duration(minutes: 1) : next.difference(t);
      dwell += d > cfg.dwellCap ? cfg.dwellCap : d;
    }
  }
  var visits = times.isEmpty ? 0 : 1;
  for (var k = 1; k < times.length; k++) {
    if (times[k].difference(times[k - 1]) > cfg.sessionGap) visits++;
  }
  // 진행 시간은 홈 '멈춘 자리'와 같은 항목에서 (찾아 들어간 것 중 가장 최근 것).
  // 그냥 가장 최근 것으로 하면 크롬 문서를 읽고 마지막에 쇼츠를 스친 작업이 "거의 안 본 영상"으로 감점됐음 (11-02)
  final best = items.map(itemIntent).reduce((a, b) => a > b ? a : b);
  final latest = items.where((i) => itemIntent(i) == best).reduce((a, b) => a.last.isAfter(b.last) ? a : b);
  return TaskSignals(
    dwell: dwell,
    timed: timed,
    visits: visits,
    days: {for (final t in times) DateTime(t.year, t.month, t.day)},
    last: times.last,
    titles: items.length,
    progress: parseProgress(latest.summary),
    intent: items.map(itemIntent).reduce((a, b) => a > b ? a : b),
  );
}

DateTime? _nextAfter(List<DateTime> sorted, DateTime t) {
  var lo = 0, hi = sorted.length;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (sorted[mid].isAfter(t)) {
      hi = mid;
    } else {
      lo = mid + 1;
    }
  }
  return lo < sorted.length ? sorted[lo] : null;
}

/// 0~1. 최근 [hideRecent] 안에 본 작업은 null (아직 하는 중).
double? unfinishedScore(TaskSignals s, DateTime now, {UnfinishedConfig cfg = const UnfinishedConfig()}) {
  final age = now.difference(s.last);
  if (age < cfg.hideRecent) return null;
  double frac(Duration a, Duration b) => (a.inSeconds / b.inSeconds).clamp(0.0, 1.0);
  // 잰 시간과 어림한 시간은 만점 기준이 다름 (어림은 실제보다 길게 잡힘)
  final guessed = s.dwell - s.timed;
  final dwell = (s.timed.inSeconds / cfg.fullMeasured.inSeconds + guessed.inSeconds / cfg.fullDwell.inSeconds).clamp(0.0, 1.0);
  final revisit = ((s.visits - 1) / 3).clamp(0.0, 1.0);
  final recency = age <= cfg.fresh ? 1.0 : 1 - frac(age - cfg.fresh, cfg.stale - cfg.fresh);
  final breadth = ((s.titles - 1) / 4).clamp(0.0, 1.0);
  var score = 0.35 * dwell + 0.30 * revisit + 0.25 * recency + 0.10 * breadth;
  if (s.finished) score *= 0.3;
  if (s.barelyStarted) score *= 0.5;
  return score * s.intent;
}
