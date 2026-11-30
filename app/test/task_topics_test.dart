import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/logic/clustering.dart';
import 'package:loopseen/logic/task_service.dart';
import 'package:loopseen/logic/task_topics.dart';

ClusterItem _i(String title, int minute) => ClusterItem(
    ids: [title.hashCode], first: DateTime(2026, 11, 24, 11).add(Duration(minutes: minute)), pkg: 'com.android.chrome',
    title: title, domain: 'a.com', vec: const [1, 0]);

TaskGroup _g(String name, List<ClusterItem> items) => TaskGroup(items.first.title, items)..name = name;

void main() {
  test('받은 묶음 검사: 범위 밖·겹친 번호·하나짜리·이상한 꼴은 버림', () {
    final t = cleanTopics([
      {'name': ' 컴퓨터  부품 ', 'items': [1, 0, 0, 9]},
      {'name': '혼자', 'items': [2]},
      {'name': '겹침', 'items': [1, 3]},
      {'name': 5, 'items': [2, 3]},
      'x',
    ], 4);
    expect(t.length, 1);
    expect(t.first.name, '컴퓨터 부품');
    expect(t.first.items, [0, 1]);
    expect(cleanTopics('아님', 3), isEmpty);
    expect(cleanTopics([{'name': 'x' * 30, 'items': [0, 1]}], 2), isEmpty);
  });

  test('주제로 합치기: 합친 작업은 주제 이름, 항목은 처음 본 순, 나머지는 그대로', () {
    final ddr = _g('DDR5 메모리 구매', [_i('DDR5 상품 A', 40), _i('DDR5 상품 B', 140)]);
    final pc = _g('PC 부품 견적', [_i('그래픽카드', 7000), _i('본체 견적', 7002), _i('질문', 7005)]);
    final jeju = _g('제주 여행', [_i('제주 코스', 300), _i('제주 숙소', 310)]);
    final single = TaskGroup('혼자인 글', [_i('혼자인 글', 500)]);
    final cand = [ddr, pc, jeju]; // 서버에 보낸 순서
    final out = mergeByTopics([pc, jeju, single, ddr], cand, [(name: '컴퓨터 부품', items: [0, 1])]);
    expect(out.length, 3);
    final merged = out.firstWhere((g) => g.name == '컴퓨터 부품');
    expect([for (final i in merged.items) i.title], ['DDR5 상품 A', 'DDR5 상품 B', '그래픽카드', '본체 견적', '질문']);
    expect(merged.title, '그래픽카드'); // 가장 많이 묶인 작업의 대표 제목
    expect(out, containsAll([jeju, single]));
    expect(out, isNot(contains(ddr)));
    // 번호가 후보 밖이거나 하나만 남으면 안 합침
    expect(mergeByTopics([pc, ddr], [pc, ddr], [(name: 'x', items: [0, 5])]), [pc, ddr]);
  });

  test('열쇠는 보낸 순서 그대로, 묶음은 JSON으로 오갈 수 있음', () {
    expect(topicsKey(['가', '나']), isNot(topicsKey(['나', '가'])));
    final t = [(name: '컴퓨터 부품', items: [0, 1])];
    expect(encodeTopics(t), '[{"name":"컴퓨터 부품","items":[0,1]}]');
  });
}
