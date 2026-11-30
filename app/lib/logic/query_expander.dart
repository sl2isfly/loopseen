import 'dart:convert';
import 'dart:io';

import '../data/capture_repository.dart';
import 'task_namer.dart' show relayToken, relayUrl;

const expandPrefKey = 'query_expand_on';
const maxExpandQuery = 60;
const maxExpandTerms = 6;

abstract class ExpandSource {
  /// 같은 것을 다르게 적은 말들. 실패면 null
  Future<List<String>?> terms(String query);
}

/// 중계 서버에 검색어만 보냄 (기록·제목은 안 보냄)
class RelayExpandSource implements ExpandSource {
  @override
  Future<List<String>?> terms(String query) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.postUrl(Uri.parse(relayUrl));
      req.headers.contentType = ContentType.json;
      if (relayToken.isNotEmpty) req.headers.set('x-loopseen-token', relayToken);
      req.add(utf8.encode(jsonEncode({'query': query})));
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final t = (jsonDecode(body) as Map<String, dynamic>)['terms'];
      return t is List ? t.whereType<String>().toList() : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

/// 검색어 넓히기("엔트로픽" → 앤트로픽·Anthropic·클로드). 기본 꺼짐, 실패하면 원래 검색어만.
class QueryExpander {
  final CaptureRepository repo;
  final ExpandSource source;
  final bool configured;
  QueryExpander(this.repo, {ExpandSource? source, bool? configured})
      : source = source ?? RelayExpandSource(),
        configured = configured ?? relayUrl.isNotEmpty;

  final _cache = <String, List<String>>{}; // 메모리만

  Future<bool> enabled() async => configured && (await repo.pref(expandPrefKey)) == '1';
  Future<void> setEnabled(bool on) => repo.setPref(expandPrefKey, on ? '1' : '0');

  Future<List<String>> expand(String query) async {
    var q = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (q.isEmpty || q.startsWith('/') || !await enabled()) return const [];
    if (q.length > maxExpandQuery) q = q.substring(0, maxExpandQuery);
    final hit = _cache[q];
    if (hit != null) return hit;
    final got = await source.terms(q);
    if (got == null) return const []; // 실패는 기억 안 함(다음에 다시 시도)
    final seen = {q.toLowerCase()};
    return _cache[q] = [
      for (final t in got.map((t) => t.trim()))
        if (t.isNotEmpty && seen.add(t.toLowerCase())) t,
    ].take(maxExpandTerms).toList();
  }
}
