import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/logic/clustering.dart';
import 'package:loopseen/logic/recommend.dart';
import 'package:loopseen/logic/task_service.dart';

const chrome = 'com.android.chrome', yt = 'com.google.android.youtube', ig = 'com.instagram.android';
const noMeans = ClusterMeans(null, null); // 평균 안 빼고 벡터 그대로 비교
final t0 = DateTime(2026, 12, 10, 20);

// 각도(도)로 만든 단위 벡터: 각도 차가 작을수록 뜻이 가까움
List<double> dir(double deg) => [cos(deg * pi / 180), sin(deg * pi / 180), 0];

ClusterItem item(String title, double deg, {String pkg = chrome, String? domain = 'a.com', String? author, String? summary}) =>
    ClusterItem(ids: [title.hashCode], first: t0, pkg: pkg, title: title, domain: domain, author: author, vec: dir(deg), summary: summary);

var _id = 100;
Map<String, Object?> row(String title, double deg,
        {String pkg = chrome, String? domain = 'b.com', String? author, String? summary, int daysAgo = 30, String? url}) =>
    {
      'id': _id++,
      'ts': t0.subtract(Duration(days: daysAgo)).millisecondsSinceEpoch,
      'pkg': pkg,
      'title': title,
      'author': author,
      'domain': domain,
      'summary': summary,
      'url': url,
      'deg': deg,
    };

List<RecDoc> pool(List<Map<String, Object?>> rows, {Set<String> skip = const {}}) =>
    buildRecPool(rows, (r) => dir(r['deg'] as double), noMeans, skip: skip);

void main() {
  test('뜻이 가까운 예전 기록만, 가까운 순으로', () {
    final task = [item('메모리 가격 비교 글', 0)];
    final recs = recommendFor(task, pool([
      row('램 타이밍 설명 문서', 20), // cos 20° = 0.94 ≥ 0.93: 같은 글로 보고 뺌
      row('그래픽카드 고르는 법', 40), // 0.77
      row('제주 여행 일정 짜기', 80), // 0.17
    ]), noMeans);
    expect([for (final r in recs) r.doc.title], ['그래픽카드 고르는 법']);
    expect(recs.single.near.title, '메모리 가격 비교 글');
  });

  test('거의 같은 글(제목만 조금 다른 것)과 이미 작업에 있는 제목은 뺌', () {
    final task = [item('메모리 가격 비교 글', 0)];
    final p = pool([
      row('메모리 가격 비교 글 - 사이트', 5), // 0.996: 같은 글
      row('메모리 가격 비교 글', 30), // 같은 제목
      row('파워 용량 계산', 45),
    ], skip: {'메모리 가격 비교 글'});
    expect([for (final r in recommendFor(task, p, noMeans)) r.doc.title], ['파워 용량 계산']);
  });

  test('후보는 찾아본 것만: 피드·약한 제목·다 본 영상은 빠지고, 같은 제목은 최근 것 하나', () {
    final p = pool([
      row('인스타 캡션 긴 글', 30, pkg: ig, domain: null),
      row('짧은 쇼츠', 30, pkg: yt, domain: null, summary: '0분 40초 중 0분 10초'),
      row('b.com', 30),
      row('다 본 긴 영상', 30, pkg: yt, domain: null, summary: '10분 0초 중 9분 30초'),
      row('보다 만 긴 영상', 30, pkg: yt, domain: null, summary: '10분 0초 중 3분 0초', daysAgo: 40),
      row('보다 만 긴 영상', 30, pkg: yt, domain: null, summary: '10분 0초 중 5분 0초', daysAgo: 20),
    ]);
    expect(p.length, 1);
    expect(p.single.title, '보다 만 긴 영상');
    expect(p.single.summary, '10분 0초 중 5분 0초');
    // 예전엔 보다 말았어도 나중에 끝까지 본 영상은 빠짐 (가장 최근 행으로 판단)
    expect(
        pool([
          row('나중에 다 본 영상', 30, pkg: yt, domain: null, summary: '10분 0초 중 3분 0초', daysAgo: 40),
          row('나중에 다 본 영상', 30, pkg: yt, domain: null, summary: '10분 0초 중 9분 40초', daysAgo: 20),
        ]),
        isEmpty);
  });

  test('잘린 제목과 전체 제목은 같은 글', () {
    expect(samePrefix('방어가 갑자기 비싸진 이유를 알아보자', '방어가 갑자기 비싸진 이유를 알아보자 (feat. 수산시장)'), isTrue);
    expect(samePrefix('방어가 갑자기 비싸진 이유를…', '방어가 갑자기 비싸진 이유를 알아보자'), isTrue);
    expect(samePrefix('방어 손질', '방어 손질하는 법 총정리'), isFalse); // 너무 짧은 앞부분은 같은 글로 안 봄
    expect(samePrefix('김치찌개 황금 레시피 1편 재료', '김치찌개 황금 레시피 2편 끓이기'), isFalse);
  });

  test('치우거나 작업에서 뺀 제목은 다른 날 본 행이 남아 있어도 후보에서 빠짐', () {
    final p = pool([
      row('치운 문서 제목 하나', 30, daysAgo: 40),
      {...row('치운 문서 제목 하나', 30, daysAgo: 20), 'off': 1},
      row('안 치운 문서 제목', 30),
    ]);
    expect([for (final d in p) d.title], ['안 치운 문서 제목']);
  });

  test('작업에 여러 주제가 섞여 있어도 그중 하나와 가까우면 추천', () {
    final task = [item('메모리 가격 비교 글', 0), item('모니터 주사율 정리', 90)];
    final recs = recommendFor(task, pool([row('모니터 패널 종류', 60)]), noMeans); // 두 번째와 cos 30° = 0.87
    expect(recs.single.near.title, '모니터 주사율 정리');
  });

  test('같은 채널이면 조금 덜 가까워도 추천, 짧은 명사 제목은 더 가까워야 함', () {
    final task = [item('롤 패치 노트 정리 영상', 0, pkg: yt, domain: null, author: '@ch', summary: '10분 0초 중 3분 0초')];
    // cos 73° = 0.29: 기준 0.33엔 못 미치지만 같은 채널 +0.08
    final same = row('챔피언 티어 정리', 73, pkg: yt, domain: null, author: '@ch', summary: '12분 0초 중 1분 0초');
    final other = row('다른 채널 영상 제목', 73, pkg: yt, domain: null, author: '@x', summary: '12분 0초 중 1분 0초');
    expect([for (final r in recommendFor(task, pool([same, other]), noMeans)) r.doc.title], ['챔피언 티어 정리']);
    // cos 66° = 0.41: 보통 제목이면 추천, 짧은 명사("우도")면 기준 0.45라 빠짐
    final web = [item('제주 동쪽 여행 코스 정리', 0)];
    expect(recommendFor(web, pool([row('우도', 66)]), noMeans), isEmpty);
    expect(recommendFor(web, pool([row('우도 배 시간표 안내', 66)]), noMeans), hasLength(1));
  });

  test('작성자도 글자도 안 겹치고 뜻 점수뿐이면 더 가까워야 함', () {
    final task = [item('메모리 가격 비교 글', 0)];
    // cos 69° = 0.358: 기준 0.33은 넘지만 뜻 점수뿐이라 0.38이 기준
    expect(recommendFor(task, pool([row('그래픽카드 고르는 법', 69)]), noMeans), isEmpty);
    // 글자가 겹치면("메모리 가격") 0.33 기준
    expect(recommendFor(task, pool([row('메모리 가격 추이 그래프', 69)]), noMeans), hasLength(1));
    // cos 66° = 0.407: 뜻 점수뿐이어도 추천
    expect(recommendFor(task, pool([row('그래픽카드 고르는 법', 66)]), noMeans), hasLength(1));
  });

  test('여러 작업의 추천 섞기: 작업마다 하나씩 먼저, 모자라면 나머지로, 같은 기록은 한 번', () {
    final a = TaskGroup('a', [item('작업 하나 제목', 0)]), b = TaskGroup('b', [item('작업 둘 제목', 0)]);
    RecDoc doc(int id) => pool([row('후보 문서 제목 $id', 30)]).single;
    final d1 = doc(1), d2 = doc(2), d3 = doc(3), d4 = doc(4);
    TaskRec rec(RecDoc d, double s, TaskGroup t) => TaskRec(Rec(d, s, t.items.first), t);
    final mixed = TaskService.mixRecs(
        [rec(d1, 0.9, a), rec(d2, 0.8, a), rec(d3, 0.7, a), rec(d4, 0.5, b), rec(d1, 0.4, b)], 3);
    expect([for (final r in mixed) r.rec.doc.title], [d1.title, d4.title, d2.title]);
    // 작업이 하나뿐이면 그 작업 것으로 다 채움
    expect(TaskService.mixRecs([rec(d1, 0.9, a), rec(d2, 0.8, a), rec(d3, 0.7, a)], 3), hasLength(3));
  });

  test('작업에 기준으로 쓸 제목이 없으면(피드·약한 제목뿐) 추천 없음', () {
    final task = [item('someone 게시물', 0, pkg: ig, domain: null)];
    expect(recommendFor(task, pool([row('그래픽카드 고르는 법', 10)]), noMeans), isEmpty);
  });
}
