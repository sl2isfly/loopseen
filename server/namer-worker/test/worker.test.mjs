// node --test test/  (wrangler 없이 Worker 핸들러를 직접 부름)
import test from 'node:test';
import assert from 'node:assert/strict';
import worker, { parseTitles, parseLines, renderLines, parseTodos } from '../src/index.js';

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
