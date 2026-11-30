import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/data/capture.dart';
import 'package:loopseen/logic/record_filter.dart';

Capture c(int id, String pkg, String? title, {String? summary, String? domain}) =>
    Capture(id: id, pkg: pkg, title: title, summary: summary, domain: domain, ts: DateTime(2026, 11, 25, 12, 60 - id));

void main() {
  const chrome = 'com.android.chrome', yt = 'com.google.android.youtube', ig = 'com.instagram.android';
  final rows = [
    c(1, chrome, '앤트로픽 회사 소개', domain: 'a.com'),
    c(2, chrome, '앤트로픽 회사 소개', domain: 'a.com'),
    c(3, 'com.kakao.talk', null),
    c(4, ig, '오늘 먹은 디저트 추천 모음'),
    c(5, yt, '긴 강의 영상 하나', summary: '20분 41초 중 0분 28초'),
    c(6, yt, '짧은 쇼츠 영상 하나'),
    c(7, chrome, 'a.com', domain: 'a.com'),
    c(8, ig, 'someone 게시물'),
  ];
  List<int> ids(RecordView v, {int limit = 200}) => [for (final x in filterRecords(rows, v, limit: limit)) x.id];

  test('찾아본 것: 웹·긴 영상만, 같은 제목은 최근 것만, 약한 제목·빈 제목 뺌', () => expect(ids(RecordView.sought), [1, 5]));
  test('스친 것: 인스타·쇼츠, 임시 제목 뺌', () => expect(ids(RecordView.feed), [4, 6]));
  test('전체는 아무것도 안 뺌', () => expect(ids(RecordView.all), [1, 2, 3, 4, 5, 6, 7, 8]));
  test('상한', () => expect(ids(RecordView.all, limit: 3), [1, 2, 3]));
}
