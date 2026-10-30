import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/logic/clustering.dart';
import 'package:loopseen/logic/vectors.dart';

ClusterItem item(String title, List<double> v,
        {String pkg = 'yt', String? author, String? domain, int minute = 0}) =>
    ClusterItem(
      ids: [title.hashCode],
      first: DateTime(2026, 10, 28, 12).add(Duration(minutes: minute)),
      pkg: pkg,
      title: title,
      author: author,
      domain: domain,
      vec: normalize(v),
    );

// 묶음을 "제목|제목" 문자열로 (Set은 == 비교가 안 돼서)
List<String> titles(List<ClusterItem> items, List<List<int>> groups) =>
    [for (final g in groups) ([for (final i in g) items[i].title]..sort()).join('|')];
String grp(List<String> t) => (List.of(t)..sort()).join('|');

void main() {
  test('약한 제목', () {
    expect(isWeakTitle('junhanjunhwan 게시물', null), isTrue);
    expect(isWeakTitle('pickit_.official 릴스', null), isTrue);
    expect(isWeakTitle('velog.io', 'velog.io'), isTrue);
    expect(isWeakTitle('bbc.com/technology', 'bbc.com'), isTrue);
    expect(isWeakTitle('아니 근데', null), isTrue);
    expect(isWeakTitle('잉어', 'namu.wiki'), isFalse); // 웹 문서 이름은 짧아도 뜻이 분명
    expect(isWeakTitle('좋아요 413개. 조회수 2만회. 1년 전 더보기', null), isTrue);
    expect(isWeakTitle('동영상 282개', null), isTrue);
    expect(isWeakTitle('기내 유실물 조회', 'm.flyasiana.com'), isFalse);
    expect(isWeakTitle('Lost Dreams.. ✨', null), isFalse);
  });

  test('언어 판정', () {
    expect(isKorean('아이폰 듀오 논란'), isTrue);
    expect(isKorean('Kygo, Max McNown - Take Me Back 한글가사'), isFalse);
    expect(isKorean('Thousands of years fr'), isFalse);
  });

  test('같은 주제는 묶이고 다른 주제는 갈림', () {
    final items = [
      item('아이폰 듀오 화면 문제', [1, 0.1, 0, 0], minute: 0),
      item('아이폰 듀오 공식 광고 논란', [0.95, 0.15, 0, 0], minute: 300),
      item('리센느 신곡 안무', [0, 0, 1, 0.1], minute: 600),
      item('리센느 원이 직캠', [0, 0, 0.9, 0.2], minute: 900),
    ];
    // 평균 빼기는 제목이 적으면 안 함 (minMeanSamples)
    final g = titles(items, clusterTasks(items, cfg: const ClusterConfig(threshold: 0.5)));
    expect(g, containsAll([
      grp(['아이폰 듀오 화면 문제', '아이폰 듀오 공식 광고 논란']),
      grp(['리센느 신곡 안무', '리센느 원이 직캠']),
    ]));
  });

  test('약한 제목끼리는 뜻으로 안 묶이고, 같은 작성자·시간으로만 붙음', () {
    final items = [
      item('aaa 게시물', [1, 0, 0, 0], pkg: 'ig', author: 'aaa', minute: 0),
      item('bbb 게시물', [1, 0, 0, 0], pkg: 'ig', author: 'bbb', minute: 600),
      item('aaa의 오늘 그림 일기', [0, 1, 0, 0], pkg: 'ig', author: 'aaa', minute: 5),
    ];
    final g = titles(items, clusterTasks(items, cfg: const ClusterConfig(threshold: 0.12)));
    // 임시 제목 둘은 벡터가 같아도 안 묶임. aaa 임시 제목은 같은 작성자 + 30분 안이라 aaa 캡션과 묶임
    expect(g, contains(grp(['aaa 게시물', 'aaa의 오늘 그림 일기'])));
    expect(g, contains('bbb 게시물'));
  });

  test('대표 제목은 약하지 않은 것 중에서', () {
    final items = [
      item('liminal.school 게시물', [1, 0, 0, 0], minute: 0),
      item('리미널 스쿨 - 유진의 생존일기', [1, 0.1, 0, 0], minute: 1),
    ];
    expect(items[representative(items, [0, 1])].title, '리미널 스쿨 - 유진의 생존일기');
  });

  test('같은 사이트: m.·www.는 떼고 비교', () {
    expect(siteOf('m.flyasiana.com'), siteOf('flyasiana.com'));
    expect(siteOf('www.bbc.com'), 'bbc.com');
    expect(siteOf('mail.google.com'), 'mail.google.com');
    expect(siteOf(null), '');
  });

  test('빈 입력', () => expect(clusterTasks([]), isEmpty));
}
