// node --test test/  (wrangler 없이 Worker 핸들러를 직접 부름)
import test from 'node:test';
import assert from 'node:assert/strict';
import worker, { parseTitles } from '../src/index.js';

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
