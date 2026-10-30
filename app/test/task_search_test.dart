import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/logic/task_search.dart';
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

  test('빈 결과', () => expect(groupHitsByTask<String>([], (_) => null), isEmpty));
}
