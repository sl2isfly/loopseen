import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/logic/search_eval.dart';
import 'package:loopseen/logic/search_rank.dart';
import 'package:loopseen/logic/vectors.dart';

// 문서가 몇 개뿐이면 평균 빼기가 벡터를 뒤집어 버려서, 평균 빼기와 무관한 테스트는 평균 0으로
final zero3 = Float64List(3);
final zero2 = Float64List(2);

SearchDoc doc(int id, String title, List<double> v, {String? author, String? domain}) =>
    SearchDoc(id, title, author, domain, normalize(v));

void main() {
  test('글자 조각: 띄어쓰기·대소문자 무시', () {
    expect(bigrams('타이어 가격'), {'타이', '이어', '어가', '가격'});
    expect(bigrams('Git'), {'gi', 'it'});
    expect(bigrams('a'), {'a'});
    expect(bigrams(''), isEmpty);
  });

  test('글자 일치 비율은 제목·작성자·사이트 모두에서', () {
    final q = bigrams('flyasiana');
    expect(lexicalOverlap(q, doc(1, '기내 유실물 조회', [1, 0], domain: 'm.flyasiana.com')), 1.0);
    expect(lexicalOverlap(bigrams('리센느'), doc(1, '신곡 안무', [1, 0], author: '@리센느어택')), 1.0);
    expect(lexicalOverlap(q, doc(1, '잉어', [1, 0])), 0.0);
  });

  test('뜻이 비슷하면 글자가 하나도 안 겹쳐도 찾음', () {
    final docs = [doc(1, '다크서클은 왜 생길까요?', [1, 0, 0]), doc(2, '프렌치토스트 비법', [0, 1, 0]), doc(3, '타이어 가격', [0, 0, 1])];
    final r = rankDocs(normalize([0.9, 0.1, 0]), '눈 밑이 어두운 이유', docs, mode: RankMode.raw);
    expect(r.first.doc.title, '다크서클은 왜 생길까요?');
  });

  test('뜻 점수가 비슷하면 글자가 겹치는 쪽이 위로 (hybrid)', () {
    final docs = [doc(1, '금호타이어 크루젠 가격비교', [1, 0.05, 0]), doc(2, '자동차 보험 비교', [1, 0, 0.05])];
    final q = normalize([1, 0.02, 0.03]);
    expect(rankDocs(q, '타이어 가격', docs, mode: RankMode.hybrid, mean: zero3).first.doc.id, 1);
  });

  test('약한 제목은 감점', () {
    final docs = [doc(1, 'pickit_.official 게시물', [1, 0]), doc(2, '너만 모르는 AI 회사로 돈 아끼는 방법', [0.97, 0.24])];
    final q = normalize([1, 0]);
    expect(rankDocs(q, 'ai 회사', docs, mode: RankMode.raw).first.doc.id, 1);
    expect(rankDocs(q, 'ai 회사', docs, mode: RankMode.hybridWeak, mean: zero2).first.doc.id, 2);
  });

  test('같은 제목은 최근 행 하나만', () {
    final docs = [doc(1, '향어', [1, 0]), doc(5, '향어', [1, 0]), doc(3, '잉어', [0.5, 0.5])];
    final r = rankDocs(normalize([1, 0]), '물고기', docs, mode: RankMode.raw);
    expect(r.map((s) => s.doc.id), [5, 3]);
  });

  test('평가 정답 판정', () {
    expect(isHit('기내 유실물 조회', ['기내 유실물']), isTrue);
    expect(isHit('붕어빵 장사한 썰(2)', ['=붕어']), isFalse);
    expect(isHit('붕어', ['=붕어']), isTrue);
  });
}
