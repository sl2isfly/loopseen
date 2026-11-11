import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/logic/todo_linker.dart';

Float32List v(double a, double b, double c) => Float32List.fromList([a, b, c]);

void main() {
  final mean = v(1, 1, 1);
  // 평균을 빼면: 작업 A 항목은 (+x), 작업 B 항목은 (+y)
  final tasks = {
    'A': [v(2, 1, 1), v(1.5, 1, 1)],
    'B': [v(1, 2, 1)],
  };

  test('가까운 작업에 연결', () {
    final r = TodoLinker.link({1: v(3, 1, 1)}, tasks, mean);
    expect(r, {1: 'A'});
  });

  test('두 작업 중 높은 쪽', () {
    // 평균 뺀 값 (0.2, 1, 0): B 쪽이 훨씬 가까움
    final r = TodoLinker.link({1: v(1.2, 2, 1)}, tasks, mean);
    expect(r, {1: 'B'});
  });

  test('모두 기준 미만이면 빈 맵', () {
    // 평균 뺀 값 (0,0,1): 두 작업 모두 직교
    final r = TodoLinker.link({1: v(1, 1, 2)}, tasks, mean);
    expect(r, isEmpty);
  });

  test('영벡터·빈 입력은 연결 안 함', () {
    expect(TodoLinker.link({1: v(1, 1, 1)}, tasks, mean), isEmpty);
    expect(TodoLinker.link({}, tasks, mean), isEmpty);
    expect(TodoLinker.link({1: v(3, 1, 1)}, {}, mean), isEmpty);
  });
}
