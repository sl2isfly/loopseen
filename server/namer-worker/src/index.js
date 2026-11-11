// 룹시 작업 이름 중계 서버 (Cloudflare Worker)
// 앱은 키 없이 제목 몇 개만 보냄 → 여기서 Anthropic 키를 붙여 Claude Haiku에 묻고 이름만 돌려줌.
// 제목은 저장하지도, 로그에 남기지도 않음. 모델·프롬프트·토큰 상한은 서버가 정함(앱이 바꿀 수 없음).
//
// 요청:  POST /  {"titles": ["제목1", "제목2", ...]}   헤더 x-loopseen-token: <APP_TOKEN>
// 응답:  200 {"name": "이름"} | 200 {"name": null}(거절·빈 답) | 4xx/5xx {"error": "..."}

const MODEL = 'claude-haiku-5-5';
const MAX_TITLES = 5;
const MAX_TITLE_LEN = 80;
const MAX_BODY = 4096; // 바이트
const SYSTEM =
  '사용자가 휴대폰에서 본 화면 제목 몇 개가 주어진다. 모두 같은 주제다. ' +
  '그 주제를 가리키는 짧은 한국어 이름을 붙여라. 2~12자 명사구 하나만 출력한다. 따옴표, 설명, 마침표 없이. ' +
  '"관심사", "작업", "모음" 같은 말은 붙이지 않는다. 고유명사(사람·게임·제품 이름)는 그대로 써도 된다.';

const MAX_PHRASE = 40;
const MAX_POLISHED = 20;
const POLISH_SYSTEM =
  "사용자가 카톡에서 말해 놓은 할 일 문구가 주어진다. 그것을 '~하기' 꼴의 짧은 한국어 한 줄로 다듬어라. " +
  '사람 이름은 그대로 둔다. 설명, 따옴표, 마침표를 붙이지 말고 결과 한 줄만 출력한다.';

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

export default {
  async fetch(request, env, _ctx, upstream = fetch) {
    if (request.method !== 'POST') return json({ error: 'POST만 받아요' }, 405);
    if (!env.ANTHROPIC_API_KEY) return json({ error: '서버 설정 없음' }, 500);
    if (env.APP_TOKEN && !sameToken(request.headers.get('x-loopseen-token'), env.APP_TOKEN)) {
      return json({ error: '인증 실패' }, 401);
    }

    const raw = await request.text();
    if (new TextEncoder().encode(raw).length > MAX_BODY) return json({ error: '너무 커요' }, 413);
    let body;
    try {
      body = JSON.parse(raw);
    } catch {
      return json({ error: 'JSON이 아니에요' }, 400);
    }
    if (!body || typeof body !== 'object') return json({ error: 'JSON 객체가 아니에요' }, 400);
    const hasTitles = 'titles' in body;
    const hasPhrase = 'phrase' in body;
    if (hasTitles === hasPhrase) return json({ error: 'titles나 phrase 중 하나만 보내요' }, 400);
    let system = SYSTEM;
    let content;
    if (hasPhrase) {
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
          model: MODEL,
          max_tokens: 1024,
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
