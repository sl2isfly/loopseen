import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/logic/title_clean.dart';

void main() {
  test('해시태그·보이지 않는 글자 빼기', () {
    expect(cleanTitle('전자레인지는 불도 없이 어떻게 데울까? #shorts​'), '전자레인지는 불도 없이 어떻게 데울까?');
    expect(cleanTitle('거의 조카 꼬시듯 하는 효연 ㅋㅋㅋ  #리센느​ #미나미​'), '거의 조카 꼬시듯 하는 효연 ㅋㅋㅋ');
    expect(cleanTitle('순위 #1 공개'), '순위 #1 공개');
  });
  test('해시태그만 있으면 # 만 뗌', () {
    expect(cleanTitle('#리그오브레전드'), '리그오브레전드');
  });
  test('말줄임 뒤 더 보기 빼기, 그냥 more는 남김', () {
    expect(cleanTitle('16:45 — swept the petals… more'), '16:45 — swept the petals');
    expect(cleanTitle('tell me more'), 'tell me more');
  });
  test('잘린 캡션', () {
    expect(isTruncationOf('16:45 — swept the petals, painted th', '16:45 — swept the petals, painted the leaves. 4 to go.'), isTrue);
    expect(isTruncationOf('짧은 제목', '짧은 제목 더 긴 것'), isFalse);
  });
}
