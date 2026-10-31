// 한 명세로 pptx와 HTML 미리보기를 같이 만든다 (미리보기는 Chrome으로 찍어 확인용)
const fs = require('fs');
const path = require('path');
const pptxgen = require('pptxgenjs');

const FONT = 'Malgun Gothic';
const C = {
  dark: '102A28', teal: '0F766E', tealSoft: 'E3F1EF', ink: '1F2933', mute: '5B6670',
  line: 'D5DBDF', bg: 'FFFFFF', paper: 'F4F7F7', amber: 'E8A33D', amberSoft: 'FBF0DD', white: 'FFFFFF',
};
const W = 13.333, H = 7.5;

// ── 요소 만들기 ──
const T = (x, y, w, h, text, o = {}) => ({ k: 'text', x, y, w, h, text, ...o });
const R = (x, y, w, h, fill, o = {}) => ({ k: 'rect', x, y, w, h, fill, ...o });
const IMG = (x, y, w, h, file) => ({ k: 'img', x, y, w, h, file });
const ARROW = (x1, y1, x2, y2, color = C.mute) => ({ k: 'arrow', x1, y1, x2, y2, color });

const title = (t, sub) => [
  T(0.7, 0.5, 11.9, 0.8, t, { size: 32, bold: true, color: C.ink }),
  ...(sub ? [T(0.7, 1.28, 11.9, 0.5, sub, { size: 16, color: C.mute })] : []),
];
const num = (x, y, n, fill = C.teal) => [R(x, y, 0.56, 0.56, fill, { round: 1 }), T(x, y, 0.56, 0.56, String(n), { size: 18, bold: true, color: C.white, align: 'center', valign: 'middle' })];
const card = (x, y, w, h, head, body, o = {}) => [
  R(x, y, w, h, o.fill || C.paper, { radius: 0.12 }),
  T(x + 0.3, y + 0.25, w - 0.6, 0.5, head, { size: o.headSize || 19, bold: true, color: o.headColor || C.ink }),
  T(x + 0.3, y + 0.8, w - 0.6, h - 1.0, body, { size: o.bodySize || 15, color: o.bodyColor || C.mute }),
];
const stat = (x, y, w, big, label, o = {}) => [
  T(x, y, w, 1.1, big, { size: o.size || 54, bold: true, color: o.color || C.teal }),
  T(x, y + 1.1, w, 0.8, label, { size: 15, color: o.labelColor || C.mute }),
];

// ── 슬라이드 ──
const slides = [];

// 1 표지
slides.push({
  bg: C.dark,
  els: [
    R(9.3, 1.2, 5.2, 5.2, '1C4744', { round: 1 }),
    R(10.3, 2.2, 3.2, 3.2, C.dark, { round: 1 }),
    T(0.9, 2.0, 8, 0.5, '앱프로그래밍 중간발표', { size: 18, color: '8FC7BF' }),
    T(0.9, 2.6, 8.5, 1.3, '룹시 Loop&seen', { size: 60, bold: true, color: C.white }),
    T(0.9, 3.95, 8.3, 1.0, '여러 앱에서 본 것을 하나의 일로 묶어\n하다 만 일을 다시 이어주는 앱', { size: 22, color: 'D7E7E4' }),
    T(0.9, 6.3, 8, 0.5, '컴퓨터공학과 · 박병욱', { size: 16, color: '8FC7BF' }),
  ],
  notes: '룹시, Loop&seen 중간발표를 시작하겠습니다. 여러 앱에서 본 것을 자동으로 모아 하나의 일로 묶고, 하다 만 일을 다시 이어주는 앱입니다.',
});

// 2 문제
slides.push({
  els: [
    ...title('"그거 어디서 봤더라?"', '하나의 일이 여러 앱에 흩어지고, 끊기면 다시 찾기 어렵다'),
    ...[['네이버', '"제주 숙소" 검색'], ['인스타그램', '숙소 후기 게시물'], ['유튜브', '제주 브이로그']].flatMap(([a, b], i) => [
      R(0.7 + i * 2.75, 2.3, 2.35, 1.6, C.paper, { radius: 0.12 }),
      T(0.95 + i * 2.75, 2.5, 1.9, 0.5, a, { size: 18, bold: true, color: C.ink }),
      T(0.95 + i * 2.75, 3.05, 1.9, 0.6, b, { size: 14, color: C.mute }),
      ...(i < 2 ? [ARROW(3.08 + i * 2.75, 3.1, 3.42 + i * 2.75, 3.1)] : []),
    ]),
    T(0.7, 4.3, 7.9, 1.6, '일이 중간에 끊기면 기록은 앱마다 따로 남는다.\n방문 기록·시청 기록은 앱 안에서만 보이고, 서로 이어지지 않는다.\n북마크는 그 순간 직접 눌러야 하는데, 끊긴 일은 대개 저장 없이 끊긴다.', { size: 16, color: C.ink, lineSpacing: 1.5 }),
    R(9.1, 2.3, 3.55, 3.6, C.dark, { radius: 0.12 }),
    T(9.4, 2.55, 3.0, 0.4, '끊긴 일로 돌아오는 데', { size: 15, color: 'D7E7E4' }),
    T(9.4, 3.0, 3.0, 1.1, '평균 23분', { size: 40, bold: true, color: C.white }),
    T(9.4, 4.05, 3.0, 1.2, '중단된 일의 82%는 같은 날 다시 하지만, 돌아오는 데 시간이 든다', { size: 13, color: 'D7E7E4' }),
    T(9.4, 5.35, 3.0, 0.4, 'Gloria Mark, UC 어바인', { size: 11, color: '8FC7BF' }),
  ],
  notes: '여행을 준비할 때 네이버에서 검색하고, 인스타에서 후기를 보고, 유튜브에서 영상을 봅니다. 일이 끊기면 기록이 앱마다 따로라서 어디서 봤는지 하나씩 뒤져야 합니다. 연구에 따르면 끊긴 일로 돌아오는 데 평균 23분이 걸립니다.',
});

// 3 룹시가 하는 일
const steps = [
  ['자동 기록', '켜둔 앱에서 본 화면의 제목·작성자를 저장 버튼 없이 남긴다'],
  ['작업 묶기', '앱이 달라도 뜻이 비슷하거나 같은 작성자·사이트면 한 작업으로'],
  ['하다 만 일', '오래·여러 번 봤는데 끝내지 못한 작업을 홈 화면 카드로'],
  ['기억 검색', '정확한 단어 대신 흐릿한 설명으로 찾기'],
];
slides.push({
  els: [
    ...title('룹시가 하는 일', '본 것을 모으고, 묶고, 하다 만 일을 먼저 보여준다'),
    ...steps.flatMap(([h, b], i) => [
      R(0.7 + i * 3.05, 2.3, 2.75, 3.6, i === 2 ? C.tealSoft : C.paper, { radius: 0.12 }),
      ...num(1.0 + i * 3.05, 2.6, i + 1, i === 2 ? C.amber : C.teal),
      T(1.0 + i * 3.05, 3.4, 2.2, 0.5, h, { size: 21, bold: true, color: C.ink }),
      T(1.0 + i * 3.05, 4.0, 2.2, 1.7, b, { size: 15, color: C.mute, lineSpacing: 1.35 }),
    ]),
    T(0.7, 6.25, 11.9, 0.5, '모든 앱은 기본 꺼짐. 사용자가 켠 앱만 읽는다.', { size: 15, color: C.teal, bold: true }),
  ],
  notes: '룹시는 네 가지를 합니다. 켜둔 앱에서 본 것을 자동으로 기록하고, 앱이 달라도 같은 주제면 하나의 작업으로 묶고, 그 중 끝내지 못한 일을 홈 화면에 먼저 보여주고, 흐릿한 기억으로도 찾게 해줍니다. 핵심은 사용자가 따로 저장하지 않아도 된다는 점입니다.',
});

// 4 구조
slides.push({
  els: [
    ...title('구조: 폰 안에서 거의 다 한다', '서버로 나가는 건 작업 이름용 제목 몇 개뿐'),
    IMG(0.7, 2.0, 7.6, 5.16, 'arch.png'),
    ...card(8.85, 1.95, 3.8, 1.65, '폰 안 AI', 'EmbeddingGemma로 뜻 비교·묶기·검색. 인터넷 없이 동작'),
    ...card(8.85, 3.8, 3.8, 1.65, '서버 AI (선택)', 'Claude Haiku로 작업 이름만. 실패하면 대표 제목'),
    ...card(8.85, 5.65, 3.8, 1.65, '3레이어', 'Flutter 화면 / Dart 로직 / Kotlin 수집기 + SQLite'),
  ],
  notes: '구조입니다. 초록 테두리 안이 전부 폰 안입니다. Kotlin 접근성 수집기가 화면에서 필요한 것만 골라 SQLite에 저장하고, Dart 작업 엔진이 폰 안의 EmbeddingGemma 모델로 뜻을 비교해 묶고 검색합니다. 서버로 나가는 건 작업 이름을 지을 때 제목 몇 개뿐이고, 이것도 설정에서 켰을 때만입니다.',
});

// 5 수집
const apps = [['Chrome · 네이버 앱', '페이지 제목, 주소, 첫 문단'], ['유튜브', '영상 제목, 채널, 재생 위치'], ['인스타그램', '작성자, 게시물 글 앞부분'], ['카카오톡', '채팅에서 연 링크 페이지만']];
slides.push({
  els: [
    ...title('수집: 접근성 서비스 + 앱별 규칙', '앱마다 화면 구조가 달라서 "어느 글자가 제목인지"를 앱별로 정했다'),
    ...apps.flatMap(([a, b], i) => [
      R(0.7, 2.2 + i * 1.12, 6.2, 0.95, i % 2 ? C.bg : C.paper, { radius: 0.1, border: C.line }),
      T(1.0, 2.2 + i * 1.12, 2.6, 0.95, a, { size: 17, bold: true, color: C.ink, valign: 'middle' }),
      T(3.6, 2.2 + i * 1.12, 3.2, 0.95, b, { size: 15, color: C.mute, valign: 'middle' }),
    ]),
    R(7.35, 2.2, 2.55, 4.3, C.tealSoft, { radius: 0.12 }),
    T(7.6, 2.4, 2.1, 0.5, '저장함', { size: 19, bold: true, color: C.teal }),
    T(7.6, 3.0, 2.1, 3.3, '제목 · 짧은 요약\n작성자\n본 시각 · 앱\n페이지 주소\n(경로까지)\n뜻 벡터', { size: 16, color: C.ink, lineSpacing: 1.5 }),
    R(10.1, 2.2, 2.55, 4.3, C.amberSoft, { radius: 0.12 }),
    T(10.35, 2.4, 2.1, 0.5, '저장 안 함', { size: 19, bold: true, color: 'A8641A' }),
    T(10.35, 3.0, 2.1, 3.3, '페이지 전문\n대화 · 입력 글자\n주소의 검색어\n· 토큰 부분\n검색 기록\n민감 앱 글자', { size: 16, color: C.ink, lineSpacing: 1.5 }),
    T(0.7, 6.75, 11.9, 0.45, '민감 앱(메신저·금융·인증)은 글자를 저장 전에 버리고 "앱 이름 + 시각"만 남긴다', { size: 14, color: C.mute }),
  ],
  notes: '수집은 안드로이드 접근성 서비스로 합니다. 앱마다 화면 구조가 달라서 어느 글자가 제목이고 작성자인지 앱별 규칙을 만들었습니다. 저장하는 건 제목, 요약, 작성자, 시각, 뜻 벡터뿐이고, 원문이나 대화, 입력한 글자는 저장하지 않습니다. 크롬은 다시 열 수 있게 페이지 주소를 경로까지만 폰 안에 남기고, 검색어나 토큰이 든 뒷부분은 버립니다. 카카오톡은 채팅에서 링크를 눌러 연 페이지만 기록합니다.',
});

// 6 작업 묶기
slides.push({
  els: [
    ...title('작업 묶기: 실제 데이터에서 부딪힌 문제', '관련 없는 제목끼리도 유사도가 높게 나와 전부 한 묶음이 됐다'),
    ...card(0.7, 2.2, 3.7, 3.0, '문제', '관련 없는 제목끼리도 유사도 평균 0.85\n→ 기준을 어떻게 잡아도 전부 한 묶음', { headColor: 'A8641A', fill: C.amberSoft }),
    ARROW(4.5, 3.7, 4.95, 3.7),
    ...card(5.05, 2.2, 3.7, 3.0, '해결', '내 기록 전체의 평균 벡터를 빼서 공통 성분 제거\n+ 같은 작성자·사이트·시간 규칙으로 보완', { headColor: C.teal, fill: C.tealSoft }),
    R(9.15, 2.2, 3.5, 3.0, C.dark, { radius: 0.12 }),
    T(9.45, 2.4, 3.0, 0.4, '기록 200개로 측정', { size: 14, color: 'D7E7E4' }),
    T(9.45, 2.85, 3.0, 0.9, '정밀도 93%', { size: 34, bold: true, color: C.white }),
    T(9.45, 3.75, 3.0, 0.9, '재현율 33%', { size: 34, bold: true, color: '8FC7BF' }),
    T(9.45, 4.6, 3.0, 0.5, '잘못 묶는 일은 드묾', { size: 13, color: 'D7E7E4' }),
    T(0.7, 5.6, 11.9, 1.2, '잘못 묶는 것이 쪼개지는 것보다 더 해로워서 기준을 보수적으로 잡았다. 대신 같은 주제(K-pop, 롤 등)가 여러 조각으로 나뉘는 게 남은 과제.', { size: 15, color: C.ink, lineSpacing: 1.4 }),
  ],
  notes: '작업 묶기에서 가장 큰 문제는 실제 데이터에서 나왔습니다. 관련 없는 제목끼리도 유사도가 평균 0.85로 다 비슷하게 나와서 전부 한 묶음이 됐습니다. 그래서 제 기록 전체의 평균 벡터를 빼서 모든 제목이 공통으로 가진 성분을 지웠고, 같은 작성자나 사이트 같은 규칙으로 보완했습니다. 기록 200개에 정답을 달아 재보니 정밀도 93퍼센트, 재현율 33퍼센트였습니다. 잘못 묶이는 일은 거의 없지만 같은 주제가 여러 조각으로 나뉩니다. 정답 라벨은 제가 직접 단 것이라 참고용 수치입니다.',
});

// 7 하다 만 일
const crit = ['머문 시간', '다시 본 횟수', '최근성', '다 본 영상은 낮춤', '의도'];
slides.push({
  els: [
    ...title('하다 만 일: 무엇을 먼저 보여줄까', '점수로 골라 홈 화면 카드로. 방금 하던 일(20분 이내)은 숨김'),
    ...crit.flatMap((c, i) => [
      R(0.7, 2.2 + i * 0.85, 5.2, 0.68, i === 4 ? C.amberSoft : C.paper, { radius: 0.34 }),
      T(1.0, 2.2 + i * 0.85, 4.7, 0.68, c, { size: 17, bold: i === 4, color: i === 4 ? 'A8641A' : C.ink, valign: 'middle' }),
    ]),
    T(0.7, 6.55, 5.6, 0.6, '의도: 찾아 본 페이지·긴 영상은 높게, 넘겨 보던 쇼츠·피드는 낮게', { size: 13, color: C.mute }),
    T(6.7, 2.2, 5.9, 0.5, '"의도" 기준을 넣기 전과 후', { size: 17, bold: true, color: C.ink }),
    T(6.7, 2.9, 2.6, 1.3, '95개', { size: 60, bold: true, color: 'B9C2C9' }),
    ARROW(9.0, 3.55, 9.6, 3.55),
    T(9.8, 2.9, 2.8, 1.3, '17개', { size: 60, bold: true, color: C.teal }),
    T(6.7, 4.35, 5.9, 1.6, '처음엔 쇼츠를 몰아 본 묶음까지 하다 만 일로 떴다. 오래 봤다고 다 이어볼 일은 아니라는 걸 실제로 써보고 알았다.', { size: 15, color: C.ink, lineSpacing: 1.4 }),
  ],
  notes: '하다 만 일은 머문 시간, 다시 본 횟수, 최근성, 영상을 끝까지 봤는지를 합쳐 점수를 매깁니다. 처음엔 쇼츠를 몰아 본 것까지 오래 봤다는 이유로 95개가 떴습니다. 그래서 의도라는 기준을 넣어, 찾아서 본 페이지나 긴 영상은 높게, 넘겨 보던 쇼츠와 피드는 낮게 봤고 17개로 줄었습니다.',
});

// 8 기억 검색
slides.push({
  els: [
    ...title('기억 검색: 단어가 안 겹쳐도 찾기', '검색어도 뜻 벡터로 바꿔 비교하고, 결과는 작업 단위로 묶어 보여준다'),
    R(0.7, 2.2, 6.6, 0.9, C.bg, { radius: 0.45, border: C.teal }),
    T(1.1, 2.2, 6.0, 0.9, '비행기에서 잃어버린 물건 찾던 거', { size: 18, color: C.ink, valign: 'middle' }),
    ARROW(4.0, 3.25, 4.0, 3.75, C.teal),
    ...card(0.7, 3.9, 6.6, 1.7, '아시아나 유실물 안내 페이지', '검색어와 겹치는 단어가 거의 없어도 뜻으로 찾음', { fill: C.tealSoft }),
    T(0.7, 5.95, 6.6, 0.9, '못 찾은 것: "릭롤"(밈), "AI한테 중고거래"(당근 = 중고거래 연결)', { size: 14, color: C.mute }),
    R(7.9, 2.2, 4.75, 4.65, C.paper, { radius: 0.12 }),
    T(8.2, 2.4, 4.2, 0.5, '실제 기록 598개, 질의 27개', { size: 15, color: C.mute }),
    ...stat(8.2, 2.95, 4.2, '20 / 27', '1위로 찾음'),
    ...stat(8.2, 4.75, 4.2, '24 / 27', '3위 안에 찾음', { color: C.ink }),
  ],
  notes: '기억 검색은 검색어도 뜻 벡터로 바꿔서 비교합니다. 예를 들어 비행기에서 잃어버린 물건 찾던 거라고 치면, 단어가 거의 겹치지 않는데도 아시아나 유실물 페이지를 찾습니다. 실제 기록 598개에 질의 27개로 재보니 20개를 1위로, 24개를 3위 안에 찾았습니다. 밈이나 당근이 중고거래라는 연결은 모델이 잘 모릅니다.',
});

// 9 4대 과제
const four = [
  ['배터리', '16.1초 → 약 1초', '인스타 2분 사용 중 룹시 CPU 시간. AI 계산을 룹시를 열 때로 미룸'],
  ['네트워크', '이름만 서버', '연결이 없으면 대표 제목. 나머지 기능은 그대로'],
  ['API 비용', '보이는 작업만', '같은 제목 묶음은 한 번만 요청, 가장 작은 모델(Haiku)'],
  ['개인정보', '제목 최대 5개만 전송', '원문·대화 저장 안 함, 켠 앱만, 언제든 지우기'],
];
slides.push({
  els: [
    ...title('수업의 4대 과제는 이렇게', '배터리 · 네트워크 · API 비용 · 개인정보'),
    ...four.flatMap(([h, big, body], i) => {
      const x = 0.7 + (i % 2) * 6.1, y = 2.1 + Math.floor(i / 2) * 2.55;
      return [
        R(x, y, 5.85, 2.3, i === 0 ? C.tealSoft : C.paper, { radius: 0.12 }),
        T(x + 0.3, y + 0.22, 5.2, 0.45, h, { size: 16, bold: true, color: C.mute }),
        T(x + 0.3, y + 0.68, 5.2, 0.75, big, { size: 28, bold: true, color: i === 0 ? C.teal : C.ink }),
        T(x + 0.3, y + 1.45, 5.3, 0.75, body, { size: 14, color: C.mute }),
      ];
    }),
  ],
  notes: '수업의 4대 과제입니다. 배터리는 처음에 다른 앱을 쓰는 동안에도 AI 계산을 해서 인스타 2분 사용에 CPU 16초를 썼는데, 계산을 룹시를 열 때로 미뤄 약 1초로 줄였습니다. 서버는 작업 이름에만 쓰고, 화면에 보이는 작업만, 같은 묶음은 한 번만 요청합니다. 개인정보는 원문을 저장하지 않고 제목 몇 개만 보냅니다.',
});

// 10 진행 상황
const weeks = [['1주', '수집기·저장소', 1], ['2주', '4개 앱 규칙·임베딩', 1], ['3주', '묶기 조정·검색', 1], ['4주', '홈·작업 상세·점수', 1], ['5주', '설정·민감 앱·이름·측정', 0.5], ['6주', '암호화·버그·최종 발표', 0]];
slides.push({
  els: [
    ...title('진행 상황', '핵심 4개 앱으로 끝까지 한 번 돌아가게 만들고, 실제로 쓰면서 고치는 중'),
    ...weeks.flatMap(([w, d, s], i) => {
      const x = 0.7 + i * 2.03;
      const fill = s === 1 ? C.teal : s ? C.amber : 'C9D1D6';
      return [
        R(x, 2.3, 1.85, 0.16, fill, { radius: 0.08 }),
        T(x, 2.6, 1.85, 0.45, w, { size: 17, bold: true, color: C.ink }),
        T(x, 3.05, 1.85, 0.9, d, { size: 14, color: C.mute }),
        T(x, 3.95, 1.85, 0.4, s === 1 ? '완료' : s ? '진행 중' : '남음', { size: 13, bold: true, color: s === 1 ? C.teal : s ? 'A8641A' : C.mute }),
      ];
    }),
    T(0.7, 4.75, 5.8, 0.5, '계획에서 바꾼 것', { size: 19, bold: true, color: C.ink }),
    T(0.7, 5.3, 5.8, 1.8, '지원 앱: 여러 개 → 핵심 4개 먼저, 품질 확인 후 확장\n카카오톡: 제외 → 채팅에서 연 링크만\n피드백 학습: 버튼만 두고 학습은 생략', { size: 15, color: C.ink, lineSpacing: 1.5 }),
    T(6.9, 4.75, 5.8, 0.5, '실제로 써보며 추가한 것', { size: 19, bold: true, color: C.ink }),
    T(6.9, 5.3, 5.8, 1.8, '수집 멈춤 알림: 서비스가 꺼져 이틀, 유튜브 업데이트로 쇼츠가 하루 기록 0건이었는데 몰랐음\n→ 6시간마다 점검, 안 쌓이면 알림', { size: 15, color: C.ink, lineSpacing: 1.5 }),
  ],
  notes: '진행 상황입니다. 4주차까지 계획한 것은 끝났고, 5주차 작업을 하고 있습니다. 계획에서 바꾼 것은 지원 앱을 핵심 4개부터 완성한 것인데, 앱 수보다 묶기 품질을 실제 데이터로 확인하는 게 먼저라고 판단했습니다. 실제로 써보면서 수집 멈춤 알림을 추가했습니다. 서비스가 꺼지거나 앱이 업데이트되면 수집이 조용히 끊기는 걸 직접 겪었기 때문입니다.',
});

// 11 남은 일
const todo = [['저장소 암호화', 'SQLCipher, 키는 안드로이드 Keystore'], ['작업 이름 실제 연결', '코드는 완성, 실제 서버로는 아직 확인 못 함'], ['배터리 소모량', '충전기 빼고 mAh 단위로 측정'], ['묶기 재현율', '같은 주제가 조각나는 문제(33%) 개선']];
slides.push({
  els: [
    ...title('남은 일과 한계'),
    ...todo.flatMap(([h, b], i) => [
      ...num(0.7, 1.75 + i * 1.15, i + 1),
      T(1.5, 1.7 + i * 1.15, 5.0, 0.45, h, { size: 19, bold: true, color: C.ink }),
      T(1.5, 2.15 + i * 1.15, 5.2, 0.5, b, { size: 14, color: C.mute }),
    ]),
    R(7.1, 1.7, 5.55, 3.7, C.paper, { radius: 0.12 }),
    T(7.4, 1.95, 5.0, 0.5, '한계', { size: 19, bold: true, color: C.ink }),
    T(7.4, 2.55, 5.0, 3.6, '삼성 인터넷처럼 화면을 안 내주는 앱은 못 읽음\n유튜브·인스타는 게시물 주소가 없어 앱 안 검색으로 이어줌\n앱 업데이트로 화면 구조가 바뀌면 규칙을 고쳐야 함\n모델이 밈·신조어는 잘 모름', { size: 15, color: C.ink, lineSpacing: 1.55 }),
  ],
  notes: '남은 일은 저장소 암호화, 작업 이름을 실제 서버에 연결해 확인하는 것, 충전기를 뺀 상태에서 배터리 소모량을 재는 것, 그리고 묶기 재현율 개선입니다. 한계로는 화면을 안 내주는 앱은 읽을 수 없고, 게시물 주소가 없어서 정확한 위치로 바로 가지 못하고 앱 안 검색으로 이어준다는 점이 있습니다.',
});

// 12 마무리
slides.push({
  bg: C.dark,
  els: [
    R(9.3, 1.2, 5.2, 5.2, '1C4744', { round: 1 }),
    R(10.3, 2.2, 3.2, 3.2, C.dark, { round: 1 }),
    T(0.9, 2.6, 8.5, 1.2, '감사합니다', { size: 54, bold: true, color: C.white }),
    T(0.9, 3.8, 8.3, 0.8, '질문 받겠습니다', { size: 22, color: 'D7E7E4' }),
    T(0.9, 6.3, 8, 0.5, '룹시 Loop&seen · 컴퓨터공학과 박병욱', { size: 16, color: '8FC7BF' }),
  ],
  notes: '이상입니다. 질문 받겠습니다.',
});

// ── pptx ──
const pres = new pptxgen();
pres.layout = 'LAYOUT_WIDE';
pres.title = '룹시 Loop&seen 중간발표';
pres.author = '박병욱';
pres.theme = { headFontFace: FONT, bodyFontFace: FONT };

const runs = (t, o) => t.split('\n').map((line, i, arr) => ({ text: line, options: { breakLine: i < arr.length - 1 } }));

slides.forEach((s, si) => {
  const sl = pres.addSlide();
  sl.background = { color: s.bg || C.bg };
  for (const e of s.els) {
    if (e.k === 'rect') {
      const shape = e.round ? pres.shapes.OVAL : e.radius ? pres.shapes.ROUNDED_RECTANGLE : pres.shapes.RECTANGLE;
      const o = { x: e.x, y: e.y, w: e.w, h: e.h, fill: { color: e.fill }, line: e.border ? { color: e.border, width: 1 } : { type: 'none' } };
      if (e.radius) o.rectRadius = Math.min(e.radius / Math.min(e.w, e.h), 0.5);
      sl.addShape(shape, o);
    } else if (e.k === 'text') {
      sl.addText(runs(e.text), {
        x: e.x, y: e.y, w: e.w, h: e.h, isTextBox: true, margin: 0, fontFace: FONT, fontSize: e.size,
        bold: !!e.bold, color: e.color, align: e.align || 'left', valign: e.valign || 'top',
        lineSpacingMultiple: e.lineSpacing || 1.15, fit: 'none',
      });
    } else if (e.k === 'img') {
      sl.addImage({ path: path.join(__dirname, e.file), x: e.x, y: e.y, w: e.w, h: e.h });
    } else if (e.k === 'arrow') {
      sl.addShape(pres.shapes.LINE, {
        x: Math.min(e.x1, e.x2), y: Math.min(e.y1, e.y2), w: Math.abs(e.x2 - e.x1) || 0.001, h: Math.abs(e.y2 - e.y1) || 0.001,
        flipH: e.x2 < e.x1, flipV: e.y2 < e.y1, line: { color: e.color, width: 2, endArrowType: 'triangle' },
      });
    }
  }
  if (si > 0 && si < slides.length - 1) {
    sl.addText(String(si + 1), { x: 12.3, y: 6.95, w: 0.6, h: 0.35, isTextBox: true, margin: 0, fontFace: FONT, fontSize: 11, color: C.mute, align: 'right' });
  }
  sl.addNotes(s.notes || '');
});

// ── HTML 미리보기 ──
const PX = 96;
const html = ['<!doctype html><html><head><meta charset="utf-8"><style>body{margin:0;background:#888}.s{position:relative;width:1280px;height:720px;overflow:hidden;margin:0 0 8px}.s *{position:absolute;box-sizing:border-box;margin:0}.t{font-family:"Malgun Gothic";white-space:pre-wrap;word-break:keep-all;overflow-wrap:break-word;display:flex;flex-direction:column}</style></head><body>'];
slides.forEach((s, si) => {
  html.push(`<div class="s" id="s${si + 1}" style="background:#${s.bg || C.bg}">`);
  for (const e of s.els) {
    const box = `left:${e.x * PX}px;top:${e.y * PX}px;width:${e.w * PX}px;height:${e.h * PX}px`;
    if (e.k === 'rect') {
      const rad = e.round ? '50%' : e.radius ? `${e.radius * PX}px` : '0';
      html.push(`<div style="${box};background:#${e.fill};border-radius:${rad};${e.border ? `border:1px solid #${e.border}` : ''}"></div>`);
    } else if (e.k === 'text') {
      const jc = e.valign === 'middle' ? 'center' : 'flex-start';
      html.push(`<div class="t" style="${box};font-size:${e.size * 96 / 72}px;font-weight:${e.bold ? 700 : 400};color:#${e.color};text-align:${e.align || 'left'};justify-content:${jc};line-height:${(e.lineSpacing || 1.15) * 1.33}">${e.text.replace(/&/g, '&amp;').replace(/</g, '&lt;')}</div>`);
    } else if (e.k === 'img') {
      html.push(`<img src="${e.file}" style="${box}">`);
    } else if (e.k === 'arrow') {
      const x1 = e.x1 * PX, y1 = e.y1 * PX, x2 = e.x2 * PX, y2 = e.y2 * PX;
      html.push(`<svg style="left:0;top:0" width="1280" height="720"><defs><marker id="m${si}${x1}${y1}" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="6" markerHeight="6" orient="auto"><path d="M0,0L10,5L0,10z" fill="#${e.color}"/></marker></defs><line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="#${e.color}" stroke-width="2.6" marker-end="url(#m${si}${x1}${y1})"/></svg>`);
    }
  }
  if (si > 0 && si < slides.length - 1) html.push(`<div class="t" style="left:${12.3 * PX}px;top:${6.95 * PX}px;width:${0.6 * PX}px;font-size:${11 * 96 / 72}px;color:#${C.mute};text-align:right">${si + 1}</div>`);
  html.push('</div>');
});
html.push('</body></html>');
fs.writeFileSync(path.join(__dirname, 'deck_preview.html'), html.join('\n'));

pres.writeFile({ fileName: path.join(__dirname, 'deck.pptx') }).then(() => console.log('ok', slides.length));
