/// 비교·화면용 제목 정리 (11-09 실데이터). 수집기(YoutubeRule.clean)도 같은 일을 하지만 그 전에 들어간 옛 행이 있어서 여기서도.
/// - 보이지 않는 글자(u200b 등) → 공백
/// - 해시태그(#shorts, #리센느) 빼기. "#1"처럼 숫자만은 남김. 해시태그만 있는 제목이면 # 만 뗌
/// - 끝의 "… 더 보기"·"...more" 빼기 (인스타 캡션이 잘린 자리)
String cleanTitle(String raw) {
  final t = raw.replaceAll(_invisible, ' ');
  var s = t.replaceAll(_hashtag, ' ').replaceAll(_more, '').replaceAll(_space, ' ').replaceAll(_edge, '');
  if (s.length >= 4) return s;
  s = t.replaceAll(_more, '').replaceAll('#', ' ').replaceAll(_space, ' ').trim();
  return s.isEmpty ? raw.trim() : s;
}

final _invisible = RegExp(r'[​‌‍⁠﻿]');
final _hashtag = RegExp(r'(^|\s)#[^\s#]*[A-Za-z가-힣][^\s#]*');
// "more"는 앞에 말줄임표가 있을 때만 (제목 끝 단어 more를 지우지 않게)
final _more = RegExp(r'(\s*(…|\.\.\.)\s*more|(\s*(…|\.\.\.))?\s*(더 보기|더보기))$');
final _space = RegExp(r'\s+');
final _edge = RegExp(r'^[\s|·•\-–—]+|[\s|·•\-–—…]+$');

/// 화면 폭에 잘린 캡션("07:20 — rolled out a new path. take i")이 같은 작성자의 전체 캡션 앞부분인지.
/// 잘린 쪽이 15자 이상이고 긴 쪽이 그걸로 시작하면 같은 게시물로 봄
bool isTruncationOf(String short, String long) =>
    short.length >= 15 && long.length > short.length && long.startsWith(short);
