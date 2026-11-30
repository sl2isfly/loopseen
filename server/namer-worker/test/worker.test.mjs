// node --test test/  (wrangler 없이 Worker 핸들러를 직접 부름)
import test from 'node:test';
import assert from 'node:assert/strict';
import worker, { parseTitles, parseLines, renderLines, parseTodos, parseQuery, parseTerms, expandSystem, parseNames, parseTopics } from '../src/index.js';

const env = { ANTHROPIC_API_KEY: 'k', APP_TOKEN: 'tok' };
const req = (body, token = 'tok', method = 'POST') =>
  new Request('https://x/', { method, headers: { 'x-loopseen-token': token }, body: method === 'POST' ? JSON.stringify(body) : undefined });
let seen;
const fake = (reply, status = 200) => async (url, init) => {
  seen = { url, init, body: JSON.parse(init.body) };
  return new Response(JSON.stringify(reply), { status });
};

test('제목 검사', () => {
  assert.deepEqual(parseTitles({ titles: [' a  b ', 'c', 'c'] }), ['a b', 'c']);
  assert.equal(typeof parseTitles({ titles: ['a'] }), 'string');
  assert.equal(typeof parseTitles({ titles: ['1', '2', '3', '4', '5', '6'] }), 'string');
  assert.equal(typeof parseTitles({ titles: [1, 2] }), 'string');
  assert.equal(parseTitles({ titles: ['x'.repeat(200), 'y'] })[0].length, 80);
});

test('키·모델은 서버가 붙이고 이름만 돌려줌', async () => {
  const r = await worker.fetch(req({ titles: ['a', 'b'], model: 'claude-opus-5-5', system: '무시' }), env, {},
    fake({ stop_reason: 'end_turn', content: [{ type: 'text', text: '이름' }] }));
  assert.equal(r.status, 200);
  assert.deepEqual(await r.json(), { name: '이름' });
  assert.equal(seen.init.headers['x-api-key'], 'k');
  assert.equal(seen.body.model, 'claude-haiku-5-5');
  assert.ok(!seen.body.system.includes('무시'));
  assert.equal(seen.body.messages[0].content, '- a\n- b');
});

test('토큰 틀리면 401, 모델 안 부름', async () => {
  seen = null;
  const r = await worker.fetch(req({ titles: ['a', 'b'] }, 'nope'), env, {}, fake({}));
  assert.equal(r.status, 401);
  assert.equal(seen, null);
});

test('GET 405, 큰 본문 413, 거절은 name null, 위쪽 오류 502', async () => {
  assert.equal((await worker.fetch(req(null, 'tok', 'GET'), env, {}, fake({}))).status, 405);
  assert.equal((await worker.fetch(req({ titles: ['a', 'b'], pad: 'x'.repeat(5000) }), env, {}, fake({}))).status, 413);
  const ref = await worker.fetch(req({ titles: ['a', 'b'] }), env, {}, fake({ stop_reason: 'refusal', content: [] }));
  assert.deepEqual(await ref.json(), { name: null });
  assert.equal((await worker.fetch(req({ titles: ['a', 'b'] }), env, {}, fake({}, 529))).status, 502);
});

test('phrase는 다듬기 프롬프트로 부르고 {text}를 20자로 자름', async () => {
  const r = await worker.fetch(req({ phrase: '내일 민수한테 과제 알려줘야 해' }), env, {},
    fake({ stop_reason: 'end_turn', content: [{ type: 'text', text: '민수에게 과제 알려주기 ' + '가'.repeat(30) }] }));
  assert.equal(r.status, 200);
  const j = await r.json();
  assert.equal(j.text.length, 20);
  assert.ok(j.text.startsWith('민수에게 과제 알려주기'));
  assert.equal(seen.body.messages[0].content, '내일 민수한테 과제 알려줘야 해');
  assert.ok(!JSON.stringify(seen.body).includes('titles'));
  assert.ok(seen.body.system.includes('~하기'));
  assert.equal(seen.init.headers['x-api-key'], 'k');
});

test('phrase 거절은 text null', async () => {
  const r = await worker.fetch(req({ phrase: '가나' }), env, {}, fake({ stop_reason: 'refusal', content: [] }));
  assert.deepEqual(await r.json(), { text: null });
});

test('titles와 phrase 같이·둘 다 없음·41자·빈 문구·문자열 아님은 400, 모델 안 부름', async () => {
  seen = null;
  for (const b of [{ titles: ['a', 'b'], phrase: 'x' }, {}, { phrase: 'x'.repeat(41) }, { phrase: '  ' }, { phrase: 5 }]) {
    assert.equal((await worker.fetch(req(b), env, {}, fake({}))).status, 400, JSON.stringify(b));
  }
  assert.equal(seen, null);
  const ok = await worker.fetch(req({ phrase: 'x'.repeat(40) }), env, {}, fake({ stop_reason: 'end_turn', content: [{ type: 'text', text: 'ok' }] }));
  assert.equal(ok.status, 200);
});

const L = [
  { i: 4, me: false, t: '렌즈 다 떨어졌대며' },
  { i: 5, me: true, t: '낼  안경점 가야뎀', rule: '안경점 가야뎀' },
];

test('lines 검사·그리기', () => {
  assert.deepEqual(parseLines({ lines: [L[1], L[0]] }).map((l) => l.i), [4, 5]);
  assert.equal(parseLines({ lines: L })[1].t, '낼 안경점 가야뎀');
  for (const b of [{ lines: [] }, { lines: 'x' }, { lines: [L[0]] }, { lines: [L[1], L[1]] },
    { lines: [{ i: -1, me: true, t: 'a' }] }, { lines: [{ i: 1.5, me: true, t: 'a' }] },
    { lines: [{ i: 1, me: 'y', t: 'a' }] }, { lines: [{ i: 1, me: true, t: 'a', rule: 3 }] },
    { lines: Array.from({ length: 31 }, (_, i) => ({ i, me: true, t: 'a' })) }]) {
    assert.equal(typeof parseLines(b), 'string', JSON.stringify(b).slice(0, 60));
  }
  assert.equal(renderLines(parseLines({ lines: L })), '4 [상대] 렌즈 다 떨어졌대며\n5 [나] 낼 안경점 가야뎀  (규칙 후보: 안경점 가야뎀)');
});

test('parseTodos는 내 말 번호만, 못 읽으면 null', () => {
  const ls = parseLines({ lines: L });
  assert.deepEqual(parseTodos('```json\n{"todos":[{"i":4,"phrase":"x"},{"i":5,"phrase":" 안경점  가기 "},{"i":9,"phrase":"y"},{"i":5}]}\n```', ls),
    [{ i: 5, phrase: '안경점 가기' }]);
  assert.deepEqual(parseTodos('{"todos":[]}', ls), []);
  assert.equal(parseTodos('없음', ls), null);
  assert.equal(parseTodos('{"todos":3}', ls), null);
  assert.equal(parseTodos('{깨짐', ls), null);
  assert.equal(parseTodos(`{"todos":[{"i":5,"phrase":"${'가'.repeat(50)}"}]}`, ls)[0].phrase.length, 30);
});

test('lines는 소넷·할 일 프롬프트로 부르고 todos 돌려줌', async () => {
  const r = await worker.fetch(req({ lines: L }), env, {},
    fake({ stop_reason: 'end_turn', content: [{ type: 'text', text: '{"todos":[{"i":5,"phrase":"안경점 가기"}]}' }] }));
  assert.equal(r.status, 200);
  assert.deepEqual(await r.json(), { todos: [{ i: 5, phrase: '안경점 가기' }] });
  assert.equal(seen.body.model, 'claude-sonnet-5-5');
  assert.ok(seen.body.system.includes('분류기'));
  assert.equal(seen.body.messages[0].content, '4 [상대] 렌즈 다 떨어졌대며\n5 [나] 낼 안경점 가야뎀  (규칙 후보: 안경점 가야뎀)');
  assert.equal(seen.init.headers['x-api-key'], 'k');
});

test('lines 거절·엉터리 답은 todos null, 잘못된 lines는 400', async () => {
  for (const reply of [{ stop_reason: 'refusal', content: [] }, { stop_reason: 'max_tokens', content: [{ type: 'text', text: '{"todos":[' }] },
    { stop_reason: 'end_turn', content: [{ type: 'text', text: '모르겠음' }] }]) {
    assert.deepEqual(await (await worker.fetch(req({ lines: L }), env, {}, fake(reply))).json(), { todos: null });
  }
  seen = null;
  assert.equal((await worker.fetch(req({ lines: [L[0]] }), env, {}, fake({}))).status, 400);
  assert.equal((await worker.fetch(req({ lines: L, titles: ['a', 'b'] }), env, {}, fake({}))).status, 400);
  assert.equal(seen, null);
});

test('lines는 8KB까지, 다른 요청은 4KB까지', async () => {
  const big = Array.from({ length: 30 }, (_, i) => ({ i, me: true, t: '가'.repeat(60) })); // 약 6KB
  const r = await worker.fetch(req({ lines: big }), env, {}, fake({ stop_reason: 'end_turn', content: [{ type: 'text', text: '{"todos":[]}' }] }));
  assert.equal(r.status, 200);
  assert.equal((await worker.fetch(req({ titles: ['a', 'b'], pad: '가'.repeat(1500) }), env, {}, fake({}))).status, 413);
  const huge = Array.from({ length: 30 }, (_, i) => ({ i, me: true, t: '가'.repeat(100) }));
  assert.equal((await worker.fetch(req({ lines: huge }), env, {}, fake({}))).status, 413);
});

test('검색어 검사', () => {
  assert.deepEqual(parseQuery({ query: ' 엔트로픽  회사 ' }), { query: '엔트로픽 회사' });
  for (const q of ['', '  ', 5, 'x'.repeat(61)]) assert.equal(typeof parseQuery({ query: q }), 'string');
});

test('넓힌 말: 원래 말·중복·글자 아닌 것 빼고 6개까지, 못 읽으면 빈 배열', () => {
  assert.deepEqual(parseTerms('{"terms":["claude","Claude","클로드","앤트로픽",3," "]}', '클로드'), ['claude', '앤트로픽']);
  assert.equal(parseTerms(JSON.stringify({ terms: [...'abcdefgh'] }), 'z').length, 6);
  // 긴 말은 자르지 않고 뺌 (잘린 말은 어디에도 안 맞음)
  assert.deepEqual(parseTerms(JSON.stringify({ terms: ['x'.repeat(50), 'y'.repeat(51), 'ok'] }), 'z'), ['x'.repeat(50), 'ok']);
  assert.deepEqual(parseTerms('모르겠어요', 'z'), []);
  assert.deepEqual(parseTerms('{"terms":5}', 'z'), []);
  // 설명 + 답 + 고친 답: 마지막 답을 씀
  assert.deepEqual(parseTerms('보통 말이다.\n{"terms":["otter","水獺"]}\nWait — 한자는 뺀다.\n{"terms":["otter","sea otter"]}', '수달'), ['otter', 'sea otter']);
});

test('query는 검색어만 보내고 terms를 돌려줌, 거절은 null', async () => {
  const r = await worker.fetch(req({ query: '엔트로픽' }), env, {},
    fake({ stop_reason: 'end_turn', content: [{ type: 'text', text: '{"terms":["Anthropic"]}' }] }));
  assert.deepEqual(await r.json(), { terms: ['Anthropic'] });
  assert.equal(seen.body.messages[0].content, '엔트로픽');
  assert.equal(seen.body.model, 'claude-sonnet-5-5'); // 11-30: 넓히기는 Sonnet (Haiku는 대충 적은 이름을 못 맞힘)
  const ref = await worker.fetch(req({ query: 'a' }), env, {}, fake({ stop_reason: 'refusal', content: [] }));
  assert.deepEqual(await ref.json(), { terms: null });
  seen = null;
  assert.equal((await worker.fetch(req({ query: 'a', phrase: 'b' }), env, {}, fake({}))).status, 400);
  assert.equal(seen, null);
});

test('넓히기 지시문: 번역 규칙은 한글 검색어일 때만', () => {
  assert.match(expandSystem('수달 영상'), /영어로 옮긴 말/);
  assert.doesNotMatch(expandSystem('heart 2 heart'), /영어로 옮긴 말/);
  assert.doesNotMatch(expandSystem('아이폰 pro 후기'), /영어로 옮긴 말/);
  assert.match(expandSystem('아이폰 pro 후기'), /뜻 번역 금지/);
  assert.doesNotMatch(expandSystem('otter'), /뜻 번역 금지/);
  for (const q of ['수달', 'otter']) assert.match(expandSystem(q), /정식 이름/);
});

test('주제 합치기: 이름 검사와 답 읽기', async () => {
  assert.deepEqual(parseNames({ names: [' DDR5 메모리  구매 ', 'PC 부품 견적'] }), ['DDR5 메모리 구매', 'PC 부품 견적']);
  for (const bad of [{ names: ['하나'] }, { names: 'x' }, { names: ['a', 5] }, { names: ['a', ' '] }, { names: Array(31).fill('a') }]) {
    assert.equal(typeof parseNames(bad), 'string');
  }
  // 범위 밖 번호·겹친 번호·하나짜리 묶음은 버림
  const t = parseTopics('{"topics":[{"name":" 컴퓨터 부품 ","items":[1,0,0,9]},{"name":"혼자","items":[2]},{"name":"겹침","items":[1,3]}]}', 4);
  assert.deepEqual(t, [{ name: '컴퓨터 부품', items: [0, 1] }]);
  assert.deepEqual(parseTopics('{"topics":[]}', 3), []);
  assert.equal(parseTopics('모르겠어요', 3), null);
  let seen;
  const r = await worker.fetch(req({ names: ['DDR5 메모리 구매', 'PC 부품 견적'] }), env, {}, async (_u, o) => {
    seen = JSON.parse(o.body);
    return new Response(JSON.stringify({ stop_reason: 'end_turn', content: [{ type: 'text', text: '{"topics":[{"name":"컴퓨터 부품","items":[0,1]}]}' }] }));
  });
  assert.deepEqual(await r.json(), { topics: [{ name: '컴퓨터 부품', items: [0, 1] }] });
  assert.equal(seen.messages[0].content, '0 DDR5 메모리 구매\n1 PC 부품 견적');
  assert.equal(seen.model, 'claude-sonnet-5-5');
});
