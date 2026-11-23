// 룹시 작업 이름 중계 서버 (Cloudflare Worker)
// 앱은 키 없이 제목 몇 개만 보냄 → 여기서 Anthropic 키를 붙여 Claude Haiku에 묻고 이름만 돌려줌.
// 제목은 저장하지도, 로그에 남기지도 않음. 모델·프롬프트·토큰 상한은 서버가 정함(앱이 바꿀 수 없음).
//
// 요청:  POST /  {"titles": ["제목1", "제목2", ...]}   헤더 x-loopseen-token: <APP_TOKEN>
// 응답:  200 {"name": "이름"} | 200 {"name": null}(거절·빈 답) | 4xx/5xx {"error": "..."}
// 할 일 판정: {"lines": [{"i": 3, "me": true, "t": "말풍선(가명 처리됨)", "rule": "규칙 후보"?}, ...]}
//   → 200 {"todos": [{"i": 3, "phrase": "..."}]} | {"todos": null}(거절·못 읽음 → 앱이 규칙으로)
//   말풍선은 앱이 고른 일부만 오고, 여기서도 저장·로그 안 함.

const MODEL = 'claude-haiku-5-5';
const MAX_TITLES = 5;
const MAX_TITLE_LEN = 80;
const MAX_BODY = 4096; // 바이트
const MAX_BODY_LINES = 8192; // 할 일 판정만(한글 말풍선 20여 개)
const SYSTEM =
  '사용자가 휴대폰에서 본 화면 제목 몇 개가 주어진다. 모두 같은 주제다. ' +
  '그 주제를 가리키는 짧은 한국어 이름을 붙여라. 2~12자 명사구 하나만 출력한다. 따옴표, 설명, 마침표 없이. ' +
  '"관심사", "작업", "모음" 같은 말은 붙이지 않는다. 고유명사(사람·게임·제품 이름)는 그대로 써도 된다.';

const MAX_PHRASE = 40;
const MAX_POLISHED = 20;
const POLISH_SYSTEM =
  "사용자가 카톡에서 말해 놓은 할 일 문구가 주어진다. 그것을 '~하기' 꼴의 짧은 한국어 한 줄로 다듬어라. " +
  '사람 이름은 그대로 둔다. 설명, 따옴표, 마침표를 붙이지 말고 결과 한 줄만 출력한다.';

const TODO_MODEL = 'claude-sonnet-5-5';
const MAX_LINES = 30;
const MAX_LINE_LEN = 200;
const MAX_TODO_PHRASE = 30;
// tool/todo_llm_eval의 프롬프트와 같게(보류 평가 3에서 잰 것)
const TODO_SYSTEM = `너는 메신저 대화에서 '나'(A)가 앞으로 직접 해야 하는 할 일만 골라내는 분류기야.
입력은 대화 일부만 뽑은 말풍선 목록. [나]=내 말, [상대]=상대 말(맥락용, 일부만 옴). <전화1> 같은 건 가린 값이니 그대로 써.
할 일로 뽑음: 내가 해야 한다고 말한 일(~해야 돼/~해야지/~해야겠다), 미루기(~할게/이따 함/낼 할거임/~하면 되겠다), 상대가 물은 일에 '아직'·'아 맞다'·'해야하는데'처럼 안 했다고 답한 것(대상은 상대 말에서), 상대 부탁을 내가 맡은 것.
나중에 그 일을 끝냈다고 말해도, 할 일을 말한 그 말풍선은 뽑음.
뽑지 않음: 이미 끝난 일을 말하는 말, 취소(안 해도 된대), 후회(했어야 했는데), 상대에게 시키는 말(너 ~해), 상대가 가져간 일(내가 사갈게라고 상대가 말함), 다짐·농담(살빼야지, 치킨 시켜먹어야지), 질문(~해야되지?), 상대의 할 일, 잠·밥·씻기 같은 흔한 말, 시간 약속(만나는 약속).
phrase: 할 일을 12자 안팎 한국어로. 대상 낱말은 말풍선에 쓰인 그대로 넣어(예: '롱패딩 빨기', '치과 예약전화'). 대상이 상대 말에만 있으면 거기서 가져와.
'규칙 후보'라고 붙은 건 단순 규칙이 잡은 것이라 틀릴 수 있음.
JSON 한 개만 출력: {"todos":[{"i":번호,"phrase":"..."}]}`;

const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8' },
  });

// 길이가 같아도 시간 차이로 토큰이 새지 않게
function sameToken(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string' || a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

/** 받은 본문에서 제목 목록만 꺼냄. 이상하면 오류 문자열 */
export function parseTitles(body) {
  if (!body || !Array.isArray(body.titles)) return 'titles 배열이 필요해요';
  const out = [];
  for (const t of body.titles) {
    if (typeof t !== 'string') return '제목은 문자열이어야 해요';
    const s = t.replace(/\s+/g, ' ').trim().slice(0, MAX_TITLE_LEN);
    if (s && !out.includes(s)) out.push(s);
  }
  if (out.length < 2) return '제목이 2개 이상 필요해요';
  if (out.length > MAX_TITLES) return `제목은 ${MAX_TITLES}개까지예요`;
  return out;
}

/** 다듬기 요청의 문구. 이상하면 오류 문자열, 정상이면 {phrase} */
export function parsePhrase(body) {
  if (typeof body.phrase !== 'string') return 'phrase는 문자열이어야 해요';
  const s = body.phrase.replace(/\s+/g, ' ').trim();
  if (!s) return 'phrase가 비었어요';
  if (s.length > MAX_PHRASE) return `phrase는 ${MAX_PHRASE}자까지예요`;
  return { phrase: s };
}

/** 할 일 판정 요청의 말풍선들. 이상하면 오류 문자열, 정상이면 [{i, me, t, rule?}] (번호순) */
export function parseLines(body) {
  if (!Array.isArray(body.lines)) return 'lines 배열이 필요해요';
  if (body.lines.length === 0) return 'lines가 비었어요';
  if (body.lines.length > MAX_LINES) return `lines는 ${MAX_LINES}개까지예요`;
  const out = [];
  const seenI = new Set();
  for (const l of body.lines) {
    if (!l || typeof l !== 'object') return '줄은 객체여야 해요';
    if (!Number.isInteger(l.i) || l.i < 0 || l.i > 999 || seenI.has(l.i)) return '번호가 이상해요';
    if (typeof l.me !== 'boolean' || typeof l.t !== 'string') return 'me·t가 필요해요';
    if (l.rule !== undefined && typeof l.rule !== 'string') return 'rule은 문자열이에요';
    const t = l.t.replace(/\s+/g, ' ').trim().slice(0, MAX_LINE_LEN);
    seenI.add(l.i);
    const rule = l.rule ? l.rule.replace(/\s+/g, ' ').trim().slice(0, MAX_TODO_PHRASE) : '';
    out.push(rule ? { i: l.i, me: l.me, t, rule } : { i: l.i, me: l.me, t });
  }
  if (!out.some((l) => l.me)) return '내 말이 하나는 있어야 해요';
  return out.sort((a, b) => a.i - b.i);
}

export function renderLines(lines) {
  return lines.map((l) => `${l.i} [${l.me ? '나' : '상대'}] ${l.t}${l.rule ? `  (규칙 후보: ${l.rule})` : ''}`).join('\n');
}

/** 모델 답에서 내 말풍선 번호의 할 일만. 못 읽으면 null */
export function parseTodos(text, lines) {
  const m = /\{[\s\S]*\}/.exec(text || '');
  if (!m) return null;
  let o;
  try {
    o = JSON.parse(m[0]);
  } catch {
    return null;
  }
  if (!o || !Array.isArray(o.todos)) return null;
  const mine = new Set(lines.filter((l) => l.me).map((l) => l.i));
  const out = [];
  for (const t of o.todos) {
    if (!t || !mine.has(t.i) || typeof t.phrase !== 'string') continue;
    const p = t.phrase.replace(/\s+/g, ' ').trim().slice(0, MAX_TODO_PHRASE);
    if (p) out.push({ i: t.i, phrase: p });
  }
  return out;
}

export default {
  async fetch(request, env, _ctx, upstream = fetch) {
    if (request.method !== 'POST') return json({ error: 'POST만 받아요' }, 405);
    if (!env.ANTHROPIC_API_KEY) return json({ error: '서버 설정 없음' }, 500);
    if (env.APP_TOKEN && !sameToken(request.headers.get('x-loopseen-token'), env.APP_TOKEN)) {
      return json({ error: '인증 실패' }, 401);
    }

    const raw = await request.text();
    const size = new TextEncoder().encode(raw).length;
    if (size > MAX_BODY_LINES) return json({ error: '너무 커요' }, 413);
    let body;
    try {
      body = JSON.parse(raw);
    } catch {
      return json({ error: 'JSON이 아니에요' }, 400);
    }
    if (!body || typeof body !== 'object') return json({ error: 'JSON 객체가 아니에요' }, 400);
    const hasTitles = 'titles' in body;
    const hasPhrase = 'phrase' in body;
    const hasLines = 'lines' in body;
    if (hasTitles + hasPhrase + hasLines !== 1) return json({ error: 'titles·phrase·lines 중 하나만 보내요' }, 400);
    if (!hasLines && size > MAX_BODY) return json({ error: '너무 커요' }, 413);
    let system = SYSTEM;
    let model = MODEL;
    let maxTokens = 1024;
    let content;
    let lines;
    if (hasLines) {
      lines = parseLines(body);
      if (typeof lines === 'string') return json({ error: lines }, 400);
      system = TODO_SYSTEM;
      model = TODO_MODEL;
      maxTokens = 4096;
      content = renderLines(lines);
    } else if (hasPhrase) {
      const parsed = parsePhrase(body);
      if (typeof parsed === 'string') return json({ error: parsed }, 400);
      system = POLISH_SYSTEM;
      content = parsed.phrase;
    } else {
      const titles = parseTitles(body);
      if (typeof titles === 'string') return json({ error: titles }, 400);
      content = titles.map((t) => `- ${t}`).join('\n');
    }

    let res;
    try {
      res = await upstream('https://api.anthropic.com/v1/messages', {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'x-api-key': env.ANTHROPIC_API_KEY,
          'anthropic-version': '2026-10-21',
        },
        body: JSON.stringify({
          model,
          max_tokens: maxTokens,
          output_config: { effort: 'low' },
          system,
          messages: [{ role: 'user', content }],
        }),
      });
    } catch {
      return json({ error: '모델 서버에 못 닿았어요' }, 502);
    }
    // 상태 코드만 로그 (제목·답은 안 남김)
    if (res.status !== 200) {
      // 오류 종류만(Anthropic 오류 본문엔 제목이 안 들어 있음)
      let type = null;
      try {
        type = (await res.json())?.error?.type ?? null;
      } catch {}
      console.log(`upstream ${res.status} ${type}`);
      return json({ error: '모델 서버 오류', status: res.status, type }, 502);
    }
    const data = await res.json();
    if (hasLines) {
      if (data.stop_reason !== 'end_turn') return json({ todos: null });
      const t = (data.content || []).filter((b) => b && b.type === 'text').map((b) => b.text).join('');
      return json({ todos: parseTodos(t, lines) });
    }
    const key = hasPhrase ? 'text' : 'name';
    if (data.stop_reason === 'refusal') return json({ [key]: null });
    const text = (data.content || [])
      .filter((b) => b && b.type === 'text')
      .map((b) => b.text)
      .join('')
      .trim();
    if (hasPhrase) return json({ text: text.split('\n')[0].trim().slice(0, MAX_POLISHED) || null });
    return json({ name: text || null });
  },
};
