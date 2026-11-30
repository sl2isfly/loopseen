import 'package:flutter/services.dart';

/// Kotlin 쪽(MainActivity) 채널 래퍼.
class NativeBridge {
  static const _control = MethodChannel('loopseen/control');
  static const _events = EventChannel('loopseen/events');

  static Future<List<String>> enabledApps() async =>
      (await _control.invokeListMethod<String>('getEnabledApps')) ?? [];

  static Future<void> setEnabledApps(List<String> apps) =>
      _control.invokeMethod('setEnabledApps', {'apps': apps});

  /// 민감 앱(카톡 대화·금융·인증)의 "쓴 시각"만 남길지 (기본 켬)
  static Future<bool> sensitiveTimes() async => (await _control.invokeMethod<bool>('getSensitiveTimes')) ?? true;

  static Future<void> setSensitiveTimes(bool on) => _control.invokeMethod('setSensitiveTimes', {'on': on});

  /// 카톡 대화에서 해야 할 일 뽑기 (기본 꺼짐)
  static Future<bool> kakaoTodo() async => (await _control.invokeMethod<bool>('getKakaoTodo')) ?? false;
  static Future<void> setKakaoTodo(bool on) => _control.invokeMethod('setKakaoTodo', {'on': on});
  /// 인스타 DM에서 해야 할 일 뽑기 (기본 꺼짐)
  static Future<bool> igTodo() async => (await _control.invokeMethod<bool>('getIgTodo')) ?? false;
  static Future<void> setIgTodo(bool on) => _control.invokeMethod('setIgTodo', {'on': on});
  /// 할 일 옆에 누구와의 대화인지(방·상대 이름)도 남기기 (기본 꺼짐)
  static Future<bool> todoWho() async => (await _control.invokeMethod<bool>('getTodoWho')) ?? false;
  static Future<void> setTodoWho(bool on) => _control.invokeMethod('setTodoWho', {'on': on});
  static Future<bool> todoLlm() async => (await _control.invokeMethod<bool>('getTodoLlm')) ?? false;
  static Future<void> setTodoLlm(bool on, String url, String token) =>
      _control.invokeMethod('setTodoLlm', {'on': on, 'url': url, 'token': token});
  /// 하루 한 번(저녁 8시) 하다 만 일 알림 (기본 켬)
  static Future<bool> remindDaily() async => (await _control.invokeMethod<bool>('getRemindDaily')) ?? true;

  static Future<void> setRemindDaily(bool on) => _control.invokeMethod('setRemindDaily', {'on': on});

  static Future<bool> isServiceEnabled() async =>
      (await _control.invokeMethod<bool>('isServiceEnabled')) ?? false;

  /// 폰에 깔린 앱의 아이콘 PNG (없는 앱·테스트 환경이면 null)
  static Future<Uint8List?> appIcon(String pkg, {int size = 144}) async {
    try {
      return await _control.invokeMethod<Uint8List>('appIcon', {'pkg': pkg, 'size': size});
    } catch (_) {
      return null;
    }
  }

  static Future<void> openAccessibilitySettings() =>
      _control.invokeMethod('openAccessibilitySettings');

  /// 앱 정보 화면 (APK로 깐 앱은 여기 ⋮에서 "제한된 설정 허용"을 해야 접근성을 켤 수 있음)
  static Future<void> openAppInfo() => _control.invokeMethod('openAppInfo');

  static Future<bool> notificationsAllowed() async =>
      (await _control.invokeMethod<bool>('notificationsAllowed')) ?? false;

  /// 알림 권한 요청 (안드로이드 13+). 결과는 화면으로 돌아왔을 때 [notificationsAllowed]로 다시 확인
  static Future<void> requestNotifications() => _control.invokeMethod('requestNotifications');

  static Future<String> dbPath() async =>
      (await _control.invokeMethod<String>('dbPath'))!;

  /// 기록 DB 암호화 키 (키스토어로 감싸 둔 것을 Kotlin이 풀어 줌). 처음엔 평문 DB를 암호화로 옮기느라 조금 걸림
  static Future<String> dbKey() async => (await _control.invokeMethod<String>('dbKey'))!;

  /// 원래 앱의 가장 가까운 곳 열기 (브라우저는 저장한 주소, 유튜브 제목 검색, 인스타 작성자, 위키 문서, 사이트 안 검색)
  static Future<bool> openSource(
          {required String pkg, required String title, String? author, String? domain, String? url}) async =>
      (await _control.invokeMethod<bool>(
          'openSource', {'pkg': pkg, 'title': title, 'author': author, 'domain': domain, 'url': url})) ??
      false;

  /// 디버그 빌드에서 다크 화면 확인용 (adb shell run-as com.loopseen.app touch files/force_dark)
  static Future<bool> forceDark() async => (await _control.invokeMethod<bool>('forceDark')) ?? false;

  /// 새로 저장된 행 id
  static Stream<int> inserts() =>
      _events.receiveBroadcastStream().map((e) => e as int);
}
