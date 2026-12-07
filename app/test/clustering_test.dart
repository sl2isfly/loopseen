import 'dart:math';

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
  // 작업 상세에서 뺀 항목 (12-07): 같은 제목을 다시 봐서 새 행이 붙어도 빠진 채로 남아야 함
  test('작업에서 뺀 행이 든 제목은 묶기에서 빠진다', () {
    Map<String, Object?> row(int id, String title, int minute) => {
          'id': id,
          'title': title,
          'ts': DateTime(2026, 12, 7, 10, minute).millisecondsSinceEpoch,
          'pkg': 'com.android.chrome',
          'author': null,
          'domain': 'namu.wiki',
          'summary': null,
        };
    final items = buildClusterItems(
        [row(1, '잉어', 0), row(2, '붕어', 1), row(3, '잉어', 30)], (_) => normalize([1, 0]));
    expect([for (final i in items) i.title], ['잉어', '붕어']);
    expect(dropDetached(items, {}), same(items));
    // 1번 행만 뺐어도 같은 제목의 3번 행(나중에 다시 본 것)까지 한 항목이라 같이 빠짐
    expect([for (final i in dropDetached(items, {1})) i.title], ['붕어']);
    expect([for (final i in dropDetached(items, {99})) i.title], ['잉어', '붕어']);
  });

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
    // 기본 평균은 차원이 달라 안 쓰이고, 평균 빼기는 제목이 적으면 안 함 (minMeanSamples)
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

  // 11-29: 홈은 찾아본 것만 먼저 묶음. 평균을 전체 기록으로 구해 넘기면 나눠 돌려도 한 번에 돌린 것과 같아야 함
  test('찾아본 것·피드를 나눠 묶어도 한 번에 묶은 것과 같음', () {
    final r = Random(7);
    List<double> v() => [for (var d = 0; d < 16; d++) r.nextDouble() * 2 - 1 + 0.5];
    final items = [
      for (var i = 0; i < 60; i++)
        i.isEven
            ? item('피드 제목 $i 번째', v(), pkg: 'com.instagram.android', author: 'a${i % 7}', minute: i)
            : item('문서 제목 $i 번째', v(), pkg: 'com.android.chrome', domain: 'd${i % 5}.com', minute: i * 40),
    ];
    const cfg = ClusterConfig(priorKo: null, priorOther: null, minMeanSamples: 10);
    final whole = titles(items, clusterTasks(items, cfg: cfg))..sort();
    final means = clusterMeans(items, cfg: cfg);
    final sought = [for (final i in items) if (deliberate(i)) i];
    final feed = [for (final i in items) if (!deliberate(i)) i];
    final split = [
      ...titles(sought, clusterTasks(sought, cfg: cfg, means: means, only: true)),
      ...titles(feed, clusterTasks(feed, cfg: cfg, means: means, only: false)),
    ]..sort();
    expect(split, whole);
    expect(means.ko, isNotNull);
    // only만 주면 그쪽 묶음만 나옴
    expect(titles(items, clusterTasks(items, cfg: cfg, only: true)).every((g) => g.contains('문서')), isTrue);
  });

  // 11-02 검증: 도메인만인 약한 제목은 같은 사이트 글과도 안 묶였음
  test('약한 웹 제목은 같은 사이트 글과 묶이고, 다른 주제 글끼리는 사이트만으로 안 묶임', () {
    final items = [
      item('m.dcinside.com/board/programming', [1, 0, 0, 0], domain: 'm.dcinside.com', minute: 0),
      item('ai 이거 진짜 신기한점', [1, 0, 0, 0], domain: 'm.dcinside.com', minute: 10), // 목록 보고 바로 들어간 글
      item('주식 갤러리 오늘 장 마감', [0, 1, 0, 0], domain: 'm.dcinside.com', minute: 400),
    ];
    final g = titles(items, clusterTasks(items));
    expect(g, contains(grp(['m.dcinside.com/board/programming', 'ai 이거 진짜 신기한점'])));
    expect(g, contains('주식 갤러리 오늘 장 마감'));
  });

  // 11-09 S25: 나무위키에서 며칠 간격으로 따로 본 짧은 문서들이 사이트 가산만으로 한 작업이 됐음
  test('같은 사이트 가산은 하루 안에 본 것끼리만', () {
    final items = [
      item('우도', [1, 0.3, 0, 0], pkg: 'com.android.chrome', domain: 'namu.wiki', minute: 0),
      item('오즈', [0.3, 1, 0, 0], pkg: 'com.android.chrome', domain: 'namu.wiki', minute: 3 * 24 * 60),
      item('모과', [0, 1, 0, 1.5], pkg: 'com.android.chrome', domain: 'namu.wiki', minute: 3 * 24 * 60 + 5),
    ];
    // 뜻만: 우도-오즈 0.55, 오즈-모과 0.53 (둘 다 < 0.6). 사이트 +0.10은 5분 차이인 오즈-모과만 받음 (세션 가산은 끔)
    final cfg = const ClusterConfig(
        threshold: 0.6, bonusSession: 0, priorKo: null, priorOther: null, minMeanSamples: 1000);
    final g = titles(items, clusterTasks(items, cfg: cfg));
    expect(g, containsAll(['우도', grp(['오즈', '모과'])]));
  });

  test('짧은 명사 웹 제목끼리는 같은 세션일 때만 뜻 점수', () {
    const chrome = 'com.android.chrome';
    final items = [
      item('문동균', [1, 0.5, 0], pkg: chrome, domain: 'namu.wiki', minute: 0),
      item('모과', [0.5, 1, 0], pkg: chrome, domain: 'namu.wiki', minute: 5 * 24 * 60),
      item('잉어', [0, 1, 0.5], pkg: chrome, domain: 'namu.wiki', minute: 10 * 24 * 60),
      item('붕어', [0, 0.5, 1], pkg: chrome, domain: 'namu.wiki', minute: 10 * 24 * 60 + 5),
    ];
    // 뜻만 0.8 ≥ 0.7. 문동균-모과는 세션이 달라 0, 잉어-붕어는 같은 세션이라 뜻 0.8 + 세션·사이트 가산
    const cfg = ClusterConfig(threshold: 0.7, priorKo: null, priorOther: null, minMeanSamples: 1000);
    expect(titles(items, clusterTasks(items, cfg: cfg)), containsAll(['문동균', '모과', grp(['잉어', '붕어'])]));
    const off = ClusterConfig(
        threshold: 0.7, shortNounSession: false, priorKo: null, priorOther: null, minMeanSamples: 1000);
    expect(titles(items, clusterTasks(items, cfg: off)), contains(grp(['문동균', '모과'])));
    expect(isShortNoun('우도', 'namu.wiki'), isTrue);
    expect(isShortNoun('예상치 못한 필름', 'namu.wiki'), isFalse);
    expect(isShortNoun('우도', null), isFalse);
  });

  // NN-chain(11-02)이 예전 방식(매번 전체에서 가장 가까운 쌍을 합침)과 같은 결과인지.
  // 같은 작성자·도메인 가산점으로 유사도가 똑같은 쌍이 많은 경우까지 (약한 제목끼리는 뜻 비교 0 + 가산점)
  test('피드와 찾아본 것은 뜻이 같아도 안 섞임', () {
    final items = [
      item('찌개 끓이는 법', [1, 0.05, 0], pkg: 'com.android.chrome', domain: 'a.com'),
      item('김치찌개 레시피', [1, 0, 0.05], pkg: 'com.android.chrome', domain: 'b.com', minute: 3),
      item('찌개 쇼츠', [1, 0.02, 0.02], pkg: 'com.google.android.youtube', minute: 5),
    ];
    final g = titles(items, clusterTasks(items, cfg: const ClusterConfig(priorKo: null, priorOther: null)));
    expect(g, containsAll([grp(['찌개 끓이는 법', '김치찌개 레시피']), '찌개 쇼츠']));
  });

  test('찾아본 것: 이어서 찾아본 세션이면 앱이 달라도 붙음, 세션이 다르면 안 붙음', () {
    const chrome = 'com.android.chrome', naver = 'com.nhn.android.search';
    final items = [
      item('제주 항공권 가격', [1, 0, 0], pkg: chrome, domain: 'a.com'),
      item('성산 일출봉 입장료', [0.6, 0.8, 0], pkg: naver, minute: 10),
      item('코틀린 코루틴', [0.6, 0, 0.8], pkg: chrome, domain: 'k.org', minute: 300),
    ];
    // 평균 빼기 없이: 0.6 + 세션 0.15 = 0.75 ≥ 0.7, 세션 다른 것은 0.6 < 0.7
    final cfg = const ClusterConfig(threshold: 0.7, priorKo: null, priorOther: null, minMeanSamples: 1000);
    final g = titles(items, clusterTasks(items, cfg: cfg));
    expect(g, containsAll([grp(['제주 항공권 가격', '성산 일출봉 입장료']), '코틀린 코루틴']));
  });

  test('NN-chain = 단순 average-link', () {
    final rnd = Random(7);
    for (var round = 0; round < 20; round++) {
      final items = [
        for (var i = 0; i < 45; i++) // 50개 미만: 평균 빼기 없이 비교
          item(
            rnd.nextInt(5) == 0 ? 'acc${rnd.nextInt(4)} 게시물' : 'title $round-$i 제목입니다',
            [for (var d = 0; d < 8; d++) rnd.nextDouble() - 0.5],
            pkg: rnd.nextBool() ? 'yt' : 'insta',
            author: rnd.nextInt(3) == 0 ? 'a${rnd.nextInt(5)}' : null,
            domain: rnd.nextInt(4) == 0 ? 'd${rnd.nextInt(3)}.com' : null,
            minute: rnd.nextInt(240),
          ),
      ];
      final want = titles(items, naiveAverageLink(items, const ClusterConfig()))..sort();
      final got = titles(items, clusterTasks(items))..sort();
      expect(got, want, reason: 'round $round');
    }
  });
}

// 비교용 기준: n×n 표에서 매번 가장 가까운 쌍을 찾아 합침 (예전 구현, 평균 빼기 없음 = 제목 50개 미만일 때와 같음)
List<List<int>> naiveAverageLink(List<ClusterItem> items, ClusterConfig cfg) {
  final n = items.length;
  final s = List.generate(n, (_) => List<double>.filled(n, 0));
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      final a = items[i], b = items[j];
      final weak = isWeakTitle(a.title, a.domain) || isWeakTitle(b.title, b.domain);
      var v = weak ? 0.0 : dot(a.vec, b.vec);
      if (a.author != null && a.author == b.author) v += cfg.bonusAuthor;
      final gap = [Duration.zero, a.first.difference(b.last), b.first.difference(a.last)].reduce((x, y) => x > y ? x : y);
      if (siteOf(a.domain).isNotEmpty && siteOf(a.domain) == siteOf(b.domain) && gap <= cfg.siteWindow) {
        v += weak ? cfg.bonusDomain + cfg.bonusWeakSite : cfg.bonusDomain;
      }
      if (a.pkg == b.pkg && a.first.difference(b.first).abs() <= cfg.timeWindow) v += cfg.bonusTime;
      s[i][j] = s[j][i] = v;
    }
  }
  final alive = List.filled(n, true), size = List.filled(n, 1);
  final members = List.generate(n, (i) => [i]);
  while (true) {
    var best = double.negativeInfinity, bi = -1, bj = -1;
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j < n; j++) {
        if (alive[i] && alive[j] && s[i][j] > best) {
          best = s[i][j];
          bi = i;
          bj = j;
        }
      }
    }
    if (bi < 0 || best < cfg.threshold) break;
    for (var k = 0; k < n; k++) {
      if (alive[k] && k != bi && k != bj) s[bi][k] = s[k][bi] = (s[bi][k] * size[bi] + s[bj][k] * size[bj]) / (size[bi] + size[bj]);
    }
    size[bi] += size[bj];
    alive[bj] = false;
    members[bi].addAll(members[bj]);
  }
  return [for (var i = 0; i < n; i++) if (alive[i]) members[i]];
}
