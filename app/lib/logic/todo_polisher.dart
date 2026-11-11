import 'dart:convert';
import 'dart:io';

import '../data/capture_repository.dart';
import '../data/todo_repository.dart';

/// "말해 놓은 일" 문구 다듬기 — 선택 기능, 기본 꺼짐.
/// 켜면 카톡에서 뽑은 문구(최대 40자) 하나씩이 중계 서버로 감. 꺼져 있으면 아무것도 안 보냄.
/// 실패·거절이면 원래 문구를 그대로 씀(polished를 안 채움).

const _url = String.fromEnvironment('NAMER_URL', defaultValue: 'https://api.anthropic.com/v1/messages');
const _token = String.fromEnvironment('NAMER_TOKEN');

const todoPolishPrefKey = 'todo_polish_on';

/// 서버가 돌려준 문구 정리. 이상하면 null
String? cleanPolished(String raw) {
  final line = raw.trim().split('\n').first.trim();
  final s = line.replaceAll(RegExp(r'''^[\s"'“”‘’「」『』*#\-·:]+|[\s"'“”‘’「」『』*.。]+$'''), '');
  if (s.isEmpty || s.length > 24) return null;
  return s;
}

abstract class PolishSource {
  Future<String?> polish(String phrase);
}

/// 중계 서버: {"phrase": "..."} 보내고 {"text": "..."} 받음 (RelayNameSource와 같은 방식)
class RelayPolishSource implements PolishSource {
  final String url, token;
  RelayPolishSource({this.url = _url, this.token = _token});

  @override
  Future<String?> polish(String phrase) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.postUrl(Uri.parse(url));
      req.headers.contentType = ContentType.json;
      if (token.isNotEmpty) req.headers.set('x-loopseen-token', token);
      final p = phrase.length > 40 ? phrase.substring(0, 40) : phrase;
      req.add(utf8.encode(jsonEncode({'phrase': p})));
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != 200) return null;
      final text = (jsonDecode(body) as Map<String, dynamic>)['text'];
      return text is String ? cleanPolished(text) : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

class TodoPolisher {
  final TodoRepository repo;
  final PolishSource source;
  final CaptureRepository prefs;
  TodoPolisher(this.repo, this.source, this.prefs);

  Future<bool> enabled() async => (await prefs.pref(todoPolishPrefKey)) == '1';
  Future<void> setEnabled(bool on) => prefs.setPref(todoPolishPrefKey, on ? '1' : '0');

  /// 켜졌을 때 polished 없는 active 항목을 한 번에 최대 8개. 다듬어 저장한 수를 돌려줌
  Future<int> polishNew() async {
    if (!await enabled()) return 0;
    var n = 0, asked = 0;
    for (final t in await repo.active()) {
      if (t.polished != null) continue;
      if (asked >= 8) break;
      asked++;
      try {
        final text = await source.polish(t.phrase);
        if (text == null || text.isEmpty) continue;
        await repo.setPolished(t.id, text);
        n++;
      } catch (_) {
        // 이 항목만 건너뜀
      }
    }
    return n;
  }
}
