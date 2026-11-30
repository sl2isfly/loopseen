import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/logic/task_search.dart';
import 'package:loopseen/ui/format.dart';
import 'package:loopseen/logic/vectors.dart';

void main() {
  test('같은 작업 결과는 한 덩어리, 작업 순서는 가장 잘 맞은 결과 기준', () {
    final hits = [
      const Hit(1, '잉어', 0.9),
      const Hit(2, '기내 유실물 조회', 0.8),
      const Hit(3, '붕어', 0.7),
      const Hit(4, '혼자 있는 제목', 0.6),
      const Hit(5, '메기', 0.5),
    ];
    const tasks = {'잉어': 'fish', '붕어': 'fish', '메기': 'fish', '기내 유실물 조회': 'asiana'};
    final g = groupHitsByTask<String>(hits, (t) => tasks[t]);
    expect(g.map((e) => e.task), ['fish', 'asiana', null]);
    expect(g.first.hits.map((h) => h.title), ['잉어', '붕어', '메기']);
    expect(g.last.hits.single.title, '혼자 있는 제목');
  });

  test('글자 맞은 작업이 점수 낮아도 앞', () {
    final g = groupHitsByTask<String>([
      const Hit(1, '맞음', 0.1, literal: 2),
      const Hit(2, '뜻만', 0.9),
    ], (t) => t);
    expect(g.map((e) => e.task), ['맞음', '뜻만']);
    expect(g.first.literal, 2);
  });

  test('빈 결과', () => expect(groupHitsByTask<String>([], (_) => null), isEmpty));

  test('어디서 본 것인지 한 줄', () {
    expect(sourceLine('com.instagram.android', 'cosmic._.note', null), '인스타그램 · cosmic._.note');
    expect(sourceLine('com.android.chrome', null, 'namu.wiki'), 'Chrome · namu.wiki');
    expect(sourceLine('com.google.android.youtube', '', null), '유튜브');
  });

  test('시각을 평소 말로', () {
    final now = DateTime(2026, 11, 30, 10);
    expect(friendlyTime(DateTime(2026, 11, 29, 21, 40), now), '어제 밤 9:40');
    expect(friendlyTime(DateTime(2026, 11, 30, 9, 16), now), '오늘 오전 9:16');
    expect(friendlyTime(DateTime(2026, 11, 28, 0, 5), now), '그제 새벽 12:05');
    expect(friendlyTime(DateTime(2026, 11, 26, 15, 5), now), '11월 26일 오후 3:05');
  });
}
