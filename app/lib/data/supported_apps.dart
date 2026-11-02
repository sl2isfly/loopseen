class SupportedApp {
  final String name;
  final String pkg;
  final String collects; // 설정 화면에 쓰는, 이 앱에서 남기는 것
  const SupportedApp(this.name, this.pkg, this.collects);
}

/// 핵심 4개 앱 + 카톡 링크. 확장 앱은 프로브 통과 후 여기에 추가.
const supportedApps = <SupportedApp>[
  SupportedApp('Chrome', 'com.android.chrome', '페이지 제목, 주소(사이트와 경로까지), 첫 문단. 주소의 ? 뒤 값과 검색 결과는 안 남겨요'),
  SupportedApp('네이버', 'com.nhn.android.search', '앱 안에서 연 기사·글의 제목과 첫 문단. 검색 결과는 안 남겨요'),
  SupportedApp('유튜브', 'com.google.android.youtube', '영상 제목, 채널, 어디까지 봤는지. 댓글·검색 기록은 안 남겨요'),
  SupportedApp('인스타그램', 'com.instagram.android', '게시물·릴스의 작성자와 캡션 첫 줄. DM·스토리·댓글은 안 남겨요'),
  // 채팅은 안 읽고, 링크를 눌러 연 인앱 브라우저 화면만 수집
  SupportedApp('카카오톡 (링크만)', 'com.kakao.talk', '채팅에서 눌러 연 링크 페이지만. 대화·친구 이름은 읽지도 않아요'),
];

String appName(String pkg) {
  for (final a in supportedApps) {
    if (a.pkg == pkg) return a.name;
  }
  return pkg;
}
