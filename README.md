# 룹시 (Loop&seen)

여러 앱에서 본 것을 폰 안에서 자동으로 모아 하나의 "작업"으로 묶고, 하다 만 일을 알려 주고, 흐릿한 기억으로 다시 찾게 해 주는 Android 앱입니다. Flutter 앱프로그래밍 과제(개인 프로젝트)로 만들었습니다.

## 앱 소개

크롬에서 읽던 문서, 유튜브에서 보다 만 영상, 인스타에서 본 게시물은 앱마다 따로 남아서 "그거 어디서 봤더라"가 됩니다. 룹시는 사용자가 켠 앱의 화면에서 제목·요약·작성자·시각만 읽어 폰 안에 저장하고, 뜻이 가까운 것끼리 한 작업으로 묶습니다.

- 수집은 Android 접근성 서비스로 합니다. 기본은 전부 꺼져 있고, 사용자가 켠 앱만 읽습니다.
- 본문 전체, 대화, 입력한 글자는 저장하지 않습니다.
- 기록은 이 폰 안에만, 암호화(SQLCipher)해서 저장합니다. 백업에도 들어가지 않습니다.
- 묶기와 검색은 기기 안 임베딩 모델로 합니다. 서버 AI는 설정에서 켰을 때만 씁니다.

지원 앱: Chrome, 네이버 앱(인앱 브라우저), 유튜브, 인스타그램, 카카오톡(링크로 연 페이지와 "말해 놓은 일"만).

## 핵심 기능

| 기능 | 설명 |
|---|---|
| 자동 수집 | 켜 둔 앱에서 5초 넘게 본 화면의 제목, 짧은 요약, 작성자, 시각을 저장 |
| 작업으로 묶기 | 최근 14일 기록을 뜻(임베딩)과 규칙(같은 작성자·사이트·시간대)으로 묶음 |
| 이어보기 홈 | 오래 봤거나 다시 찾아온 것 중 끝내지 못한 일을 골라 보여 주고, 원래 앱으로 바로 열기 |
| 기억 검색 | 제목이 기억나지 않아도 뜻이 가까운 기록을 찾음. 오타와 다른 낱말도 받음 |
| 말해 놓은 일 | 카톡·인스타 DM에서 내가 한 "~해야 돼" 같은 말을 할 일 문구로만 저장(대화 원문은 저장 안 함, 기본 꺼짐) |
| 예전 기록 추천 | 지금 이어보는 일과 가까운, 14일보다 전에 찾아본 내 기록을 보여 줌 |
| 수집 설정 | 앱별 켜기/끄기, 민감 앱은 쓴 시각만, 기록 지우기, 6개월 지난 기록 자동 삭제 |

서버 AI를 쓰는 기능은 모두 기본 꺼짐이고, 켰을 때 보내는 것은 아래뿐입니다.

- 작업 이름 짓기: 작업당 제목 최대 5개
- 검색어 넓히기: 검색어
- 할 일 판정·문구 다듬기: 할 일 후보 말풍선과 앞뒤 내 말

## 실행 방법

### 준비물

- Flutter 3.47 (Dart 3.13 이상), Android SDK
- Android 11(API 30) 이상, arm64 기기. 에뮬레이터(x86)에서는 검색 모델이 돌지 않습니다.

### 빌드와 설치

```
cd app
flutter pub get
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

이렇게 빌드하면 서버 AI 기능만 빠지고 나머지는 모두 동작합니다. 서버 AI까지 쓰려면 아래 "환경 설정"을 보세요.

### 처음 켤 때

1. 앱을 열면 첫 실행 안내가 나옵니다.
2. 설정 › 접근성 › 설치된 앱 › "룹시 수집"을 켭니다.
   - APK로 직접 설치한 앱은 "제한된 설정"으로 막힐 수 있습니다. 앱 정보 › 오른쪽 위 ⋮ › "제한된 설정 허용"을 먼저 누릅니다.
3. 룹시 설정 탭에서 수집할 앱을 켭니다.
4. 설정 탭 "검색 모델"에서 모델을 내려받습니다(한 번만).
5. 켜 둔 앱을 쓰다가 룹시를 열면 홈과 기록에 쌓인 것이 보입니다.

### 테스트

```
cd app
flutter test                                   # Dart 로직
cd android
./gradlew :app:testDebugUnitTest               # Kotlin 수집 규칙
```

`gradlew`는 저장소에 없고 `flutter build apk`를 한 번 돌리면 생깁니다.

## 필요한 모델과 환경 설정

### 기기 안 모델

| 모델 | 용도 | 받는 방법 |
|---|---|---|
| EmbeddingGemma (`embeddinggemma-2-text-270m`, LiteRT-LM) | 묶기·검색용 임베딩 | 앱 설정 탭 "검색 모델"에서 내려받기(Hugging Face `litert-community`) |
| 할 일 분류 모델 (`app/android/app/src/main/assets/todo_clf.bin`, 약 786KB) | 규칙이 놓친 할 일 말투 보완 | APK에 포함 |

임베딩은 `flutter_edge_ai` 2.5.3 + `flutter_edge_ai_litertlm` 1.18.0으로 돌립니다. 모델을 받을 때만 인터넷을 씁니다.

### 서버 AI (선택)

Claude API를 씁니다. 키를 넣는 방법은 둘 중 하나입니다.

**1) 중계 서버(권장)**: 키를 APK에 넣지 않습니다. `server/namer-worker/`(Cloudflare Worker)를 배포하고, 앱에는 주소와 앱 토큰만 넣습니다.

```
cd server/namer-worker
npx wrangler login
npx wrangler secret put ANTHROPIC_API_KEY
npx wrangler secret put APP_TOKEN
npx wrangler deploy
```

`app/secrets.release.json`(저장소에 넣지 않음):

```json
{
  "NAMER_URL": "https://<배포한 Worker 주소>",
  "NAMER_TOKEN": "<APP_TOKEN과 같은 값>"
}
```

```
flutter build apk --release --dart-define-from-file=secrets.release.json
```

**2) 키 직접 넣기(개인 테스트용)**: `app/secrets.example.json`을 `app/secrets.json`으로 복사해 `ANTHROPIC_API_KEY`를 채우고 `--dart-define-from-file=secrets.json`으로 빌드합니다. 키가 APK에 들어가므로 배포용으로 쓰면 안 됩니다.

`secrets*.json`은 `.gitignore`에 있습니다.

### 권한

- 접근성 서비스: 켜 둔 앱의 화면 글자 읽기(사용자가 설정에서 직접 켬)
- 인터넷: 검색 모델 내려받기, 서버 AI 기능을 켰을 때
- 알림: 수집이 꺼졌을 때와 하루 한 번 이어보기 알림

## 폴더 구조

```
app/                     Flutter 앱 (com.loopseen.app)
  lib/ui/                화면: 홈, 검색, 기록, 설정, 작업 상세, 첫 실행 안내
  lib/logic/             묶기, 검색, 하다 만 일 점수, 추천, 작업 이름
  lib/data/              DB 읽기·쓰기
  android/.../collect/   Kotlin 수집기(접근성 서비스), 앱별 수집 규칙, 알림, 자동 삭제
server/namer-worker/     Claude API 중계 서버 (Cloudflare Worker)
docs/                    설계 문서, 발표 자료
legacy/                  초기 실험(접근성 프로브, 임베딩 실험)
```

구조는 3레이어입니다: 화면(Flutter) / 로직(Dart: 묶기·검색·점수) / 데이터(Kotlin 수집기 + SQLite).

## 알려진 한계

- 앱이 업데이트되어 화면 구조가 바뀌면 그 앱 수집이 조용히 끊길 수 있습니다. 그래서 "기록이 안 남고 있어요" 알림을 둡니다.
- 유튜브·인스타·네이버 앱은 페이지 주소를 읽을 수 없어 "열기"가 검색이나 작성자 화면으로 갑니다. 크롬만 본 페이지로 바로 갑니다.
- 묶기는 정밀도를 우선해서, 같은 주제가 여러 작업으로 나뉠 수 있습니다.
- 삼성 인터넷은 본문이 읽히지 않아 지원하지 않습니다.
