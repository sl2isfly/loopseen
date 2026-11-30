import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/logic/search_eval.dart';
import 'package:loopseen/logic/search_rank.dart';
import 'package:loopseen/logic/vectors.dart';

// 문서가 몇 개뿐이면 평균 빼기가 벡터를 뒤집어 버려서, 평균 빼기와 무관한 테스트는 평균 0으로
final zero3 = Float64List(3);
final zero2 = Float64List(2);

SearchDoc doc(int id, String title, List<double> v, {String? author, String? domain, String? summary}) =>
    SearchDoc(id, title, author, domain, normalize(v), summary: summary);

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

  test('요약에만 있는 말도 찾되 제목보다 약하게, 유튜브 진행 시간은 안 씀', () {
    final q = bigrams('클로드');
    expect(lexicalOverlap(q, doc(1, '앤트로픽', [1, 0], summary: '클로드를 만든 회사')), closeTo(summaryWeight, 1e-9));
    expect(lexicalOverlap(q, doc(1, '클로드', [1, 0], summary: '클로드')), 1.0);
    expect(lexicalOverlap(bigrams('41초'), doc(1, '영상', [1, 0], summary: '20분 41초 중 0분 28초')), 0.0);
  });

  test('넓힌 결과 합치기: 새 제목은 더하고 같은 제목은 높은 점수, 넓힌 쪽은 약하게', () {
    final a = doc(1, 'a', [1, 0]), b = doc(2, 'b', [1, 0]);
    final r = mergeRanked([Scored(a, 0.5)], [
      [Scored(b, 0.6), Scored(a, 0.5)],
    ]);
    expect([for (final s in r) s.doc.title], ['b', 'a']);
    expect(r.first.score, closeTo(0.51, 1e-9));
    expect(r.last.score, 0.5);
    expect(mergeRanked([Scored(a, 0.5)], []).single.score, 0.5);
    expect(mergeRanked([Scored(a, 0.5)], [[Scored(b, 0.4)]], limit: 1).single.doc.title, 'a');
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

  test('글자 일치: 낱말 전부, 짧은 영어는 첫머리만, 진행 시간 요약은 제외', () {
    final d = doc(1, '앤트로픽, 새 AI 모델 공개', [1, 0], author: '@dev', summary: '클로드 이야기');
    expect(literalMatch('앤트로픽', d), isTrue);
    expect(literalMatch('ai 앤트로픽', d), isTrue);
    expect(literalMatch('클로드', d), isTrue);
    expect(literalMatch('앤트로픽 가격', d), isFalse);
    expect(literalMatch('새ai모델', d), isTrue);
    expect(literalMatch('', d), isFalse);
    expect(literalMatch('ai', doc(2, 'email 쓰는 법', [1, 0])), isFalse);
    expect(literalMatch('롤', doc(3, '컨트롤 타워', [1, 0])), isFalse);
    expect(literalMatch('41초', doc(4, '영상', [1, 0], summary: '20분 41초 중 0분 28초')), isFalse);
  });

  test('글자 맞은 것이 뜻 점수가 낮아도, 개수 제한에서도 먼저', () {
    final docs = [doc(1, '무릎 꿇게 만드는 음악방송', [1, 0]), doc(2, '엔트로픽 소식 모음', [0, 1])];
    final r = rankDocs(normalize([1, 0]), '엔트로픽', docs, mean: zero2, limit: 1);
    expect(r.single.doc.id, 2);
    expect(r.single.literal, 2);
  });

  test('합칠 때: 원래 말 글자 > 넓힌 말 글자 > 뜻만', () {
    final a = doc(1, 'a', [1, 0]), b = doc(2, 'b', [1, 0]), c = doc(3, 'c', [1, 0]);
    final r = mergeRanked([Scored(c, 0.9), Scored(a, 0.2, literal: 2)], [
      [Scored(b, 0.3, literal: 2), Scored(a, 0.1)],
    ]);
    expect(r.map((s) => s.doc.title), ['a', 'b', 'c']);
    expect(r.map((s) => s.literal), [2, 1, 0]);
    expect(r.first.score, 0.2);
  });

  // 11-29: 검색어마다 문서 준비물을 다시 만들지 않게 한 빠른 길. 순위·글자 일치·점수가 그대로여야 함
  test('rankPrepared = rankDocs(hybridWeak)', () {
    final docs = [
      doc(1, '앤트로픽 새 모델 발표', [0.9, 0.1, 0.2], summary: '클로드를 만든 회사'),
      doc(2, '김치찌개 끓이기', [0.1, 0.9, 0.3], author: '@cook'),
      doc(3, 'velog.io', [0.5, 0.5, 0.1], domain: 'velog.io'),
      doc(4, '김치찌개 끓이기', [0.1, 0.8, 0.4], author: '@cook'), // 같은 제목: 최근 행만
      doc(5, 'cook_daily 게시물', [0.2, 0.7, 0.6], author: 'cook_daily'),
      doc(6, '긴 영상', [0.3, 0.3, 0.9], summary: '20분 41초 중 0분 28초'),
    ];
    final mean = docMean(docs, prior: null);
    final p = prepareDocs(docs, mean: mean);
    for (final (text, q) in [('엔트로픽', [0.8, 0.2, 0.1]), ('찌게 cook', [0.1, 0.9, 0.2]), ('41초 영상', [0.2, 0.2, 0.9])]) {
      final a = rankDocs(normalize(q), text, docs, mean: mean);
      final b = rankPrepared(normalize(q), text, p);
      expect([for (final s in b) s.doc.id], [for (final s in a) s.doc.id], reason: text);
      expect([for (final s in b) s.literal], [for (final s in a) s.literal], reason: text);
      for (var i = 0; i < a.length; i++) {
        expect(b[i].score, closeTo(a[i].score, 1e-5), reason: text);
      }
    }
  });

  // 11-30 폰: "heart 2 heart"로 @hearts2hearts.official 영상이 글자 일치 0이라 뜻 점수에 묻혔음
  test('글자 조각이 거의 다 겹치면 일치 1 (띄어쓰기·복수형 차이)', () {
    int lv(String q, String title, {String? author}) => literalLevel(q, doc(1, title, [1, 0], author: author));
    expect(lv('heart 2 heart', '수능 특집 영상', author: '@hearts2hearts.official'), 1);
    expect(lv('hearts2hearts', '수능 특집 영상', author: '@hearts2hearts.official'), 2);
    expect(lv('chat gpt 사용법', 'ChatGPT 사용법 정리'), 2);
    expect(lv('heart 2 heart', '하트시그널 다시보기'), 0);
    expect(lv('ai 회사', 'email 보내는 법'), 0); // 짧은 검색어는 조각 겹침으로 안 올림
    expect(lv('김치찌개 맛집', '김치찌개 끓이는 법'), 0); // 절반만 겹침
  });

  test('오타: 소리 같은 모음, 긴 말은 자모 하나 차이까지', () {
    int lv(String q, String title) => literalLevel(q, doc(1, title, [1, 0]));
    expect(lv('엔트로픽', '앤트로픽이 낸 새 모델'), 1);
    expect(lv('앤스로픽', '앤트로픽이 낸 새 모델'), 1);
    expect(lv('엔스로픽', '앤트로픽 소식'), 1); // 모음은 같은 소리라 하나 차이
    expect(lv('앤트로픽', '앤트로픽 소식'), 2);
    expect(lv('찌게', '김치 찌개 끓이기'), 1);
    expect(lv('찌게', '김치찌개 끓이기'), 1); // 낱말 중간
    expect(lv('찌게', 'MZ찌개'), 1);
    expect(lv('앤스로픽', '신앤트로픽'), 0); // 중간은 소리 같은 것만
    expect(lv('왠지', '웬지 모를'), 1);
    expect(lv('엔트로픽', '팬들 무릎꿇게 만드는 음악방송'), 0);
    expect(lv('강아지', '송아지'), 0);
    expect(lv('사과', '사고'), 0);
    expect(lv('개', '게임'), 0);
    expect(lv('엔트로픽 가격', '앤트로픽 소식'), 0);
  });

  test('평가 정답 판정', () {
    expect(isHit('기내 유실물 조회', ['기내 유실물']), isTrue);
    expect(isHit('붕어빵 장사한 썰(2)', ['=붕어']), isFalse);
    expect(isHit('붕어', ['=붕어']), isTrue);
  });
}
