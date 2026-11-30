import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/logic/clustering.dart';
import 'package:loopseen/logic/unfinished.dart';

final t0 = DateTime(2026, 10, 28, 20, 0);
DateTime at(int min) => t0.add(Duration(minutes: min));

ClusterItem item(String title, List<int> minutes, {String pkg = 'com.android.chrome', String? summary}) => ClusterItem(
      ids: [for (final m in minutes) m],
      first: at(minutes.first),
      pkg: pkg,
      title: title,
      vec: const [1, 0],
      seen: [for (final m in minutes) at(m)],
      summary: summary,
    );

void main() {
  test('진행 시간 읽기', () {
    expect(parseProgress('11분 5초 중 8분 55초'), closeTo(535 / 665, 1e-9));
    expect(parseProgress('1시간 2분 0초 중 31분 0초'), closeTo(0.5, 1e-9));
    expect(parseProgress('0분 19초 중 0분 2초'), closeTo(2 / 19, 1e-9));
    expect(parseProgress('기내에서 발견된 습득물은'), isNull);
    expect(parseProgress(null), isNull);
  });

  test('머문 시간은 다음 수집까지, 10분에서 자름', () {
    final items = [item('잉어', [0, 3])];
    final all = [at(0), at(3), at(4), at(60)];
    final s = signalsFor(items, all);
    expect(s.dwell, const Duration(minutes: 4)); // 0→3(3분) + 3→4(1분)
    final s2 = signalsFor([item('잉어', [4])], all);
    expect(s2.dwell, const Duration(minutes: 10)); // 4→60은 자리 비움으로 보고 10분
  });

  test('30분 넘게 떨어지면 다른 방문, 날짜도 셈', () {
    final s = signalsFor([item('붕어', [0, 10]), item('메기', [120, 24 * 60])], [at(0), at(10), at(120), at(24 * 60)]);
    expect(s.visits, 3);
    expect(s.days.length, 2);
    expect(s.titles, 2);
  });

  test('최근 20분 안에 본 작업은 숨김', () {
    final s = signalsFor([item('잉어', [0])], [at(0)]);
    expect(unfinishedScore(s, at(10)), isNull);
    expect(unfinishedScore(s, at(30)), isNotNull);
  });

  test('오래 보고 다시 온 작업이 한 번 스친 것보다 높음', () {
    final all = [for (var m = 0; m < 200; m += 2) at(m)];
    final deep = signalsFor([item('물고기 위키', [0, 2, 4, 6, 8, 10]), item('메기', [120, 122])], all);
    final glance = signalsFor([item('쇼츠 하나', [150])], all);
    final now = at(24 * 60);
    expect(unfinishedScore(deep, now)!, greaterThan(unfinishedScore(glance, now)!));
    expect(unfinishedScore(deep, now)!, greaterThanOrEqualTo(const UnfinishedConfig().threshold));
  });

  test('영상을 끝까지 봤으면 점수가 크게 내려감', () {
    final all = [at(0), at(5)];
    const yt = 'com.google.android.youtube';
    final half = signalsFor([item('롤 강의', [0], pkg: yt, summary: '11분 5초 중 5분 0초')], all);
    final done = signalsFor([item('롤 강의', [0], pkg: yt, summary: '11분 5초 중 10분 59초')], all);
    expect(half.finished, isFalse);
    expect(done.finished, isTrue);
    expect(unfinishedScore(done, at(60))!, lessThan(unfinishedScore(half, at(60))!));
  });

  // 11-02 홈 1순위가 "2분 16초 중 0분 0초에서 멈춤": 열자마자 나간 영상은 하다 만 일로 덜 침
  test('거의 안 보고 나간 영상은 점수가 내려감', () {
    final all = [at(0), at(5)];
    const yt = 'com.google.android.youtube';
    final half = signalsFor([item('롤 강의', [0], pkg: yt, summary: '11분 5초 중 5분 0초')], all);
    final glance = signalsFor([item('롤 강의', [0], pkg: yt, summary: '11분 5초 중 0분 3초')], all);
    expect(glance.barelyStarted, isTrue);
    expect(half.barelyStarted, isFalse);
    expect(unfinishedScore(glance, at(60))!, lessThan(unfinishedScore(half, at(60))!));
  });

  // 11-02: 크롬 문서를 읽고 마지막에 쇼츠를 스친 작업이 "거의 안 본 영상"으로 감점됐음
  test('진행 시간은 찾아본 항목 기준이라 마지막에 스친 쇼츠로 감점되지 않음', () {
    final all = [at(0), at(5), at(10)];
    const yt = 'com.google.android.youtube';
    final s = signalsFor([
      item('김치찌개', [0]),
      item('7분 김치찌개 레시피 #shorts', [10], pkg: yt, summary: '0분 40초 중 0분 1초'),
    ], all);
    expect(s.progress, isNull);
    expect(s.barelyStarted, isFalse);
  });

  test('쇼츠·인스타만 몰아본 묶음은 찾아본 일보다 낮음', () {
    const yt = 'com.google.android.youtube';
    final all = [for (var m = 0; m < 60; m++) at(m)];
    final shorts = signalsFor([
      for (var k = 0; k < 30; k++) item('쇼츠 $k', [k * 2], pkg: yt, summary: '0분 40초 중 0분 2초'),
    ], all);
    final video = signalsFor([item('롤 강의', [0, 2, 4], pkg: yt, summary: '11분 5초 중 4분 0초')], all);
    expect(shorts.intent, feedIntent);
    expect(video.intent, 1);
    final now = at(24 * 60);
    expect(unfinishedScore(shorts, now)!, lessThan(const UnfinishedConfig().threshold));
    expect(unfinishedScore(video, now)!, greaterThan(unfinishedScore(shorts, now)!));
  });

  test('일주일 넘게 안 본 작업은 최근성 0', () {
    final s = signalsFor([item('잉어', [0])], [at(0), at(1)]);
    final week = unfinishedScore(s, at(8 * 24 * 60))!;
    final day = unfinishedScore(s, at(60))!;
    expect(day - week, closeTo(0.25, 1e-9));
  });

  test('영상 진행: 본 곳·전체, 남은 분', () {
    final p = progressParts('12분 30초 중 4분 10초')!;
    expect((p.at, p.total), ('4분 10초', '12분 30초'));
    expect(progressParts('잉어는 민물고기다'), isNull);
    expect(minutesLeft('12분 30초 중 4분 10초'), 9); // 8분 20초 → 올림
    expect(minutesLeft('1시간 2분 0초 중 1시간 0분 0초'), 2);
    expect(minutesLeft('3분 0초 중 3분 0초'), isNull);
    expect(minutesLeft(null), isNull);
  });
}
