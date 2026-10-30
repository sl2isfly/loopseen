class SupportedApp {
  final String name;
  final String pkg;
  const SupportedApp(this.name, this.pkg);
}

/// 핵심 4개 앱. 확장 앱은 프로브 통과 후 여기에 추가.
const supportedApps = <SupportedApp>[
  SupportedApp('Chrome', 'com.android.chrome'),
  SupportedApp('네이버', 'com.nhn.android.search'),
  SupportedApp('유튜브', 'com.google.android.youtube'),
  SupportedApp('인스타그램', 'com.instagram.android'),
  // 채팅은 안 읽고, 링크를 눌러 연 인앱 브라우저 화면만 수집
  SupportedApp('카카오톡 (링크만)', 'com.kakao.talk'),
];

String appName(String pkg) {
  for (final a in supportedApps) {
    if (a.pkg == pkg) return a.name;
  }
  return pkg;
}
