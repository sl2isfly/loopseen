import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../data/capture_repository.dart';
import 'clustering.dart';

/// 작업 이름 만들기 (서버). 서버로 나가는 것은 이것과 문구 다듬기·할 일 판정·검색어 넓히기 넷, 모두 설정에서 켰을 때만.
/// 보내는 것: 한 작업의 제목 최대 5개 (작성자·도메인·요약·시각은 안 보냄). 민감 앱 행은 제목이 없어서 애초에 안 들어옴.
/// 키가 없거나, 설정에서 껐거나, 실패하면 이름 없이 대표 제목을 그대로 씀.

// 빌드할 때 넘김: flutter build apk --dart-define-from-file=secrets.json (secrets.json은 저장소에 안 넣음)
const _apiKey = String.fromEnvironment('ANTHROPIC_API_KEY');
// 제출용 빌드: 키 없이 중계 서버(server/namer-worker) 주소와 앱 토큰만. 키는 중계 서버가 쥠
const _url = String.fromEnvironment('NAMER_URL', defaultValue: 'https://api.anthropic.com/v1/messages');
const _token = String.fromEnvironment('NAMER_TOKEN');
const _model = 'claude-haiku-5-5';

bool get _relay => _apiKey.isEmpty && !_url.startsWith('https://api.anthropic.com/');

/// 이 빌드에서 이름 만들기를 쓸 수 있는지 (키 또는 중계 서버 주소가 있음)
bool get namerConfigured => _apiKey.isNotEmpty || _relay;

/// 중계 서버 주소·토큰 (수집기의 할 일 판정이 같은 Worker를 씀). 중계 빌드가 아니면 빈 값
String get relayUrl => _relay ? _url : '';
String get relayToken => _relay ? _token : '';

/// 키가 있으면 Anthropic에 바로(개인 폰용), 없으면 중계 서버로
NameSource defaultNameSource() => _relay ? RelayNameSource() : ClaudeNameSource();

const namerPrefKey = 'task_names_on';

/// 서버에 보낼 제목: 약한 제목(임시·도메인만) 빼고, 여러 번 본 것 → 최근 것 순으로 최대 [max]개
List<String> namingTitles(List<ClusterItem> items, {int max = 5}) {
  final strong = items.where((i) => !isWeakTitle(i.title, i.domain)).toList()
    ..sort((a, b) {
      final v = b.ids.length.compareTo(a.ids.length);
      return v != 0 ? v : b.last.compareTo(a.last);
    });
  final out = <String>[];
  for (final i in strong) {
    final clipped = namingLine(i.title);
    if (!out.contains(clipped)) out.add(clipped);
    if (out.length == max) break;
  }
  return out;
}

/// 제목이 서버에 가고 캐시 열쇠에 적히는 꼴 (공백 정리, 80자). 기록을 지울 때 그 제목이 든 열쇠를 찾는 데도 씀
String namingLine(String title) {
  final t = title.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.length > 80 ? t.substring(0, 80) : t;
}

/// 캐시 열쇠: 보낸 제목 묶음 (순서 무관)
String namingKey(List<String> titles) => (List.of(titles)..sort()).join('\n');

/// 모델 답에서 이름만 꺼냄. 이상하면 null (→ 대표 제목)
String? cleanName(String raw) {
  final line = raw.trim().split('\n').first.trim();
  var s = line.replaceAll(RegExp(r'''^[\s"'“”‘’「」『』*#\-·:]+|[\s"'“”‘’「」『』*.。]+$'''), '');
  s = s.replaceFirst(RegExp(r'^(작업\s*)?이름\s*[:：]\s*'), '').trim();
  if (s.isEmpty || s.length > 24) return null;
  return s;
}

/// 이름을 실제로 지어주는 쪽. 테스트에선 가짜로 바꿔 끼움
abstract class NameSource {
  Future<String?> name(List<String> titles);
}

class ClaudeNameSource implements NameSource {
  final String url, apiKey;
  ClaudeNameSource({this.url = _url, this.apiKey = _apiKey});

  // "관심사·작업"이라고 쓰면 이름 끝에 "관심사"가 붙어 나옴 (11-09 실제 호출: "리그 오브 레전드 관심사")
  static const _system = '사용자가 휴대폰에서 본 화면 제목 몇 개가 주어진다. 모두 같은 주제다. '
      '그 주제를 가리키는 짧은 한국어 이름을 붙여라. 2~12자 명사구 하나만 출력한다. 따옴표, 설명, 마침표 없이. '
      '"관심사", "작업", "모음" 같은 말은 붙이지 않는다. 고유명사(사람·게임·제품 이름)는 그대로 써도 된다.';

  @override
  Future<String?> name(List<String> titles) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.postUrl(Uri.parse(url));
      req.headers.contentType = ContentType.json;
      if (apiKey.isNotEmpty) req.headers.set('x-api-key', apiKey);
      req.headers.set('anthropic-version', '2026-10-21');
      req.add(utf8.encode(jsonEncode({
        'model': _model,
        'max_tokens': 1024,
        'output_config': {'effort': 'low'},
        'system': _system,
        'messages': [
          {'role': 'user', 'content': [for (final t in titles) '- $t'].join('\n')},
        ],
      })));
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != 200) return null;
      final json = jsonDecode(body) as Map<String, dynamic>;
      if (json['stop_reason'] == 'refusal') return null;
      final text = [
        for (final b in (json['content'] as List? ?? const []))
          if (b is Map && b['type'] == 'text') b['text'] as String,
      ].join();
      return cleanName(text);
    } catch (_) {
      return null; // 네트워크·시간 초과 등 → 대표 제목
    } finally {
      client.close(force: true);
    }
  }
}

/// 중계 서버: {"titles": [...]} 보내고 {"name": "..."} 받음. 모델·프롬프트는 서버가 정함
class RelayNameSource implements NameSource {
  final String url, token;
  RelayNameSource({this.url = _url, this.token = _token});

  @override
  Future<String?> name(List<String> titles) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.postUrl(Uri.parse(url));
      req.headers.contentType = ContentType.json;
      if (token.isNotEmpty) req.headers.set('x-loopseen-token', token);
      req.add(utf8.encode(jsonEncode({'titles': titles})));
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != 200) return null;
      final name = (jsonDecode(body) as Map<String, dynamic>)['name'];
      return name is String ? cleanName(name) : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

class TaskNamer {
  final CaptureRepository repo;
  final NameSource source;
  final bool configured;
  TaskNamer(this.repo, {NameSource? source, bool? configured})
      : source = source ?? defaultNameSource(),
        configured = configured ?? namerConfigured;

  Map<String, String>? _cache;
  final _failed = <String>{}; // 이번 실행에서 실패한 것은 다시 안 부름 (앱 다시 켜면 재시도)

  /// 기본 꺼짐: 켜야 제목이 서버로 감
  Future<bool> enabled() async => configured && (await repo.pref(namerPrefKey)) == '1';
  Future<void> setEnabled(bool on) => repo.setPref(namerPrefKey, on ? '1' : '0');

  Future<Map<String, String>> _names() async => _cache ??= await repo.taskNames();
  void forget() => _cache = null; // 기록 지운 뒤

  /// 캐시에 있는 이름 (없으면 null)
  Future<String?> cached(List<ClusterItem> items) async {
    final titles = namingTitles(items);
    if (titles.length < 2) return null; // 제목 하나뿐이면 그 제목이 곧 이름
    return (await _names())[namingKey(titles)];
  }

  /// 이름 없는 묶음에 서버 이름을 받아 캐시. 한 번에 [max]개까지. 받은 이름 수를 돌려줌
  Future<int> fill(List<List<ClusterItem>> groups, {int max = 8}) async {
    if (!await enabled()) return 0;
    final names = await _names();
    var asked = 0, got = 0;
    for (final items in groups) {
      if (asked >= max) break;
      final titles = namingTitles(items);
      if (titles.length < 2) continue;
      final key = namingKey(titles);
      if (names.containsKey(key) || _failed.contains(key)) continue;
      asked++;
      final name = await source.name(titles);
      if (name == null) {
        _failed.add(key);
        continue;
      }
      names[key] = name;
      await repo.saveTaskName(key, name);
      got++;
    }
    return got;
  }
}
