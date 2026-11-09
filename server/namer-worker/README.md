# 작업 이름 중계 서버 (Cloudflare Worker)

제출용 APK에 Anthropic 키를 넣지 않으려고 둔 중계 서버. 앱은 제목 최대 5개만 보내고 이름만 받는다.

- 키(`ANTHROPIC_API_KEY`)는 Worker 비밀값으로만. 저장소·앱에 없음.
- 모델(`claude-haiku-5-5`)·프롬프트·토큰 상한은 서버가 정함. 앱이 다른 모델·프롬프트를 보내도 무시.
- 제목 2~5개, 각 80자, 본문 4KB까지. 앱 토큰(`x-loopseen-token`)이 `APP_TOKEN`과 다르면 401.
- 제목·답은 저장·로그 안 함(오류 상태 코드만 로그). `observability` 꺼 둠.
- 앱 토큰은 APK에서 꺼낼 수 있어서 완전한 잠금은 아님. 남용되면 토큰 바꾸고 Anthropic 콘솔에서 키 사용 한도를 걸 것.

## 테스트

```
node --test test/
```

## 배포 (한 번)

```
npx wrangler login
npx wrangler secret put ANTHROPIC_API_KEY
npx wrangler secret put APP_TOKEN
npx wrangler deploy
```

`APP_TOKEN`은 아무 무작위 문자열(예: `node -e "console.log(crypto.randomUUID())"`). 배포하면 `https://loopseen-namer.<계정>.workers.dev` 주소가 나옴.

## 앱 빌드 (제출용)

키 없이 주소·토큰만 든 파일(예: `app/secrets.release.json`, 저장소에 안 넣음):

```json
{ "NAMER_URL": "https://loopseen-namer.<계정>.workers.dev", "NAMER_TOKEN": "<APP_TOKEN과 같은 값>" }
```

```
flutter build apk --release --dart-define-from-file=secrets.release.json
```

## 배포된 곳

`https://loopseen-namer.namer-worker.workers.dev`

- 한국 요청은 홍콩(HKG) 데이터센터로 가는데 Anthropic API는 홍콩에서 403(`forbidden`). 그래서 `wrangler.toml`에 `[placement] region = "aws:us-east-1"`.
- 위치 확인: `https://<주소>/cdn-cgi/trace`의 `colo=`.
- 오류 응답엔 Anthropic 오류 종류(`type`)만 붙임. 제목은 안 들어감.
- 요청 오는지 보기: `npx wrangler tail` (주소·상태만 나옴, 본문 안 나옴).
