# 접근성 서비스 검증 (A 후보 단일 실패 지점 테스트)

목적: S25에서 사이드로딩한 APK의 접근성 서비스가 켜지는지, 브라우저/인앱 브라우저의 URL·제목·본문이 읽히는지 확인.
일회용 테스트 앱이라 NotiSense 프로젝트와 분리해서 새 프로젝트(Flutter 빈 프로젝트나 네이티브 안드로이드)에 넣는 걸 추천.

## 1. 파일 배치 (Flutter 프로젝트 기준)

| 파일 | 위치 |
|---|---|
| ProbeAccessibilityService.kt | android/app/src/main/kotlin/<패키지 경로>/ |
| probe_accessibility_config.xml | android/app/src/main/res/xml/ (xml 폴더 없으면 생성) |

Kotlin 파일 맨 위 `package` 줄은 프로젝트의 applicationId와 맞춰야 함.

## 2. AndroidManifest.xml — `<application>` 안에 추가

```xml
<service
    android:name=".ProbeAccessibilityService"
    android:exported="true"
    android:label="A11y Probe"
    android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
    <intent-filter>
        <action android:name="android.accessibilityservice.AccessibilityService" />
    </intent-filter>
    <meta-data
        android:name="android.accessibilityservice"
        android:resource="@xml/probe_accessibility_config" />
</service>
```

## 3. strings.xml (android/app/src/main/res/values/strings.xml, 없으면 생성)

```xml
<resources>
    <string name="probe_a11y_desc">브라우저 화면 구조 읽기 테스트용 (로그만 출력)</string>
</resources>
```

## 4. 설치와 켜기 순서

1. 설정 → 보안 및 개인정보 보호 → Auto Blocker가 켜져 있으면 끄기 (APK 설치 막힘 방지)
2. APK 설치 후 설정 → 앱 → 해당 앱 → 오른쪽 위 ⋮ → "제한된 설정 허용" 항목이 보이면 켜기
3. 설정 → 접근성 → 설치된 앱(또는 다운로드한 앱) → "A11y Probe" 켜기
   (메뉴 이름은 One UI 버전에 따라 조금 다를 수 있음)
4. 안 켜지거나 회색으로 막히면, 막힌 화면의 문구를 그대로 기록

## 5. 로그 확인

```
adb logcat -s A11yProbe
```

무선 디버깅도 가능. 로그는 폰 밖으로 나가지 않고 이 PC에서만 봄.

## 6. 테스트 항목 (각각 로그 5줄 이상 캡처)

| # | 시나리오 | 기록할 것 |
|---|---|---|
| T1 | Chrome에서 검색 후 결과 페이지 열기 | URL 노드(id)와 값, 전체 URL인지 도메인만인지, 제목 노드, 본문 텍스트 노드 유무 |
| T2 | Samsung Internet에서 같은 페이지 열기 | 위와 동일 |
| T3 | 네이버 앱 안에서 링크 열기(인앱 브라우저) | 제목·본문 노드 유무, URL 노드 유무 |
| T4 | 카카오톡 대화방의 링크 열기(인앱 브라우저) | 위와 동일 |

## 7. 판정 기준

- 통과: 서비스가 켜지고, T1~T4 중 브라우저 2개 + 인앱 1개 이상에서 제목 또는 본문 텍스트가 읽힘
- URL이 안 읽혀도 실패 아님: 제목 + 본문 일부로 수집하는 설계로 전환 (URL 의존 줄이기)
- 실패: 서비스가 아예 안 켜짐, 또는 T3/T4 본문이 전부 빈 노드

## 8. 부작용 체크 (30분 사용 후)

- 브라우저 툴바가 스크롤해도 숨겨지지 않는 현상이 생기는지 (접근성 서비스와 충돌 사례가 있음)
- 설정 → 배터리 → 앱별 사용량에서 이 앱이 상위에 뜨는지

## 9. 끝나면

접근성 서비스를 꺼두기. 로그에는 화면에서 읽힌 글자가 남으니, 공유할 땐 민감한 줄을 지우고 보내기.
