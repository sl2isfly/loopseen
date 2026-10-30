import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/logic/vectors.dart';

void main() {
  test('BLOB으로 저장했다 읽어도 값이 같다', () {
    final v = normalize([3.0, 4.0, 0.0]);
    final back = decodeVec(encodeVec(v));
    expect(back.length, 3);
    expect(back[0], closeTo(0.6, 1e-6));
    expect(back[1], closeTo(0.8, 1e-6));
  });

  test('4의 배수가 아닌 위치에 있는 BLOB도 읽힌다', () {
    final raw = encodeVec([1.5, -2.0]);
    final big = Uint8List(raw.length + 3)..setRange(3, 3 + raw.length, raw);
    final back = decodeVec(Uint8List.sublistView(big, 3));
    expect(back.toList(), [1.5, -2.0]);
  });

  test('가까운 순으로, 같은 제목은 최근 행 하나만', () {
    final docs = {
      1: (title: '향어', vec: normalize([1.0, 0.0])),
      2: (title: '빙수', vec: normalize([0.0, 1.0])),
      3: (title: '향어', vec: normalize([1.0, 0.0])),
      4: (title: '멸치과', vec: normalize([1.0, 0.3])),
    };
    final hits = rank(normalize([1.0, 0.1]), docs);
    expect(hits.map((h) => h.title).toList(), ['향어', '멸치과', '빙수']);
    expect(hits.first.id, 3);
  });

  test('limit', () {
    final docs = {for (var i = 0; i < 30; i++) i: (title: 't$i', vec: normalize([1.0, i.toDouble()]))};
    expect(rank(normalize([1.0, 0.0]), docs, limit: 5).length, 5);
  });
}
