import '../data/supported_apps.dart';

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

String two(int n) => n.toString().padLeft(2, '0');

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// "오늘", "어제", "N일 전" (날짜 기준)
String dayWord(DateTime t, DateTime now) {
  final d = dayOf(now).difference(dayOf(t)).inDays;
  if (d <= 0) return '오늘';
  if (d == 1) return '어제';
  if (d < 7) return '$d일 전';
  return '${t.month}월 ${t.day}일';
}

/// "오늘 21:40", "어제 21:40", "10월 26일 21:40"
String when(DateTime t, DateTime now) {
  final d = dayOf(now).difference(dayOf(t)).inDays;
  final hm = '${two(t.hour)}:${two(t.minute)}';
  if (d <= 0) return '오늘 $hm';
  if (d == 1) return '어제 $hm';
  return '${t.month}월 ${t.day}일 $hm';
}

/// "어제 밤 9:40", "오늘 오전 9:16", "11월 26일 오후 3:05" — 24시간 숫자 대신 평소 말로
String friendlyTime(DateTime t, DateTime now) {
  final d = dayOf(now).difference(dayOf(t)).inDays;
  final day = d <= 0 ? '오늘' : d == 1 ? '어제' : d == 2 ? '그제' : '${t.month}월 ${t.day}일';
  final part = t.hour < 6 ? '새벽' : t.hour < 12 ? '오전' : t.hour < 18 ? '오후' : '밤';
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$day $part $h:${two(t.minute)}';
}

/// 오래된 기록이 언제 것인지: "3주 전", 5주 넘으면 "10월 28일" (추천 줄; 한 줄에 앱·작성자와 같이 들어가서 짧게)
String agoLine(DateTime t, DateTime now) {
  final d = dayOf(now).difference(dayOf(t)).inDays;
  if (d < 7) return dayWord(t, now);
  return d < 35 ? '${d ~/ 7}주 전' : '${t.month}월 ${t.day}일';
}

String dateLine(DateTime now) => '${now.month}월 ${now.day}일 ${_weekdays[now.weekday - 1]}요일';

/// "약 24분", "약 1시간 10분"
String duration(Duration d) {
  final m = d.inMinutes;
  if (m < 1) return '1분 미만';
  if (m < 60) return '약 $m분';
  return '약 ${m ~/ 60}시간${m % 60 == 0 ? '' : ' ${m % 60}분'}';
}

String apps(Iterable<String> pkgs) => pkgs.map(appName).join(' · ');

/// 어디서 본 것인지 한 줄: "인스타그램 · cosmic._.note", "유튜브 · @채널", "Chrome · namu.wiki"
String sourceLine(String pkg, String? author, String? domain) => [
      appName(pkg),
      if (author != null && author.isNotEmpty) author,
      if (domain != null && domain.isNotEmpty) domain,
    ].join(' · ');

// 그림 문자(이모지·기호) — 인사말에는 안 씀 (taste-skill: 인사말에 이모지 금지)
final _pictographs = RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}\u{200D}]', unicode: true);

String plain(String s) => s.replaceAll(_pictographs, '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// 긴 제목을 인사말에 넣을 때
String clip(String s, int n) => s.length <= n ? s : '${s.substring(0, n).trimRight()}…';
