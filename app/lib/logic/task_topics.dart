import 'dart:convert';
import 'dart:io';

import 'task_namer.dart' show relayToken, relayUrl;

/// 같은 큰 주제의 작업 합치기 (서버, 11-30).
/// 폰 안 뜻 비교는 낱말이 다른 같은 주제를 못 이음: 닷새 간격으로 본 DDR5 상품 페이지("DDR5 메모리 구매")와
/// 본체 견적 글("PC 부품 견적")이 따로 떴음. → 이미 지어진 작업 이름들만 서버에 보내 같은 주제끼리 골라 받음.
/// 보내는 것은 작업 이름뿐(제목·기록·시각 없음). "AI로 작업 이름 짓기"를 켠 경우에만, 실패하면 안 합침.
typedef Topic = ({String name, List<int> items});

abstract class TopicSource {
  /// [names]의 번호로 된 묶음들. 실패면 null
  Future<List<Topic>?> group(List<String> names);
}

const maxTopicNames = 30;

class RelayTopicSource implements TopicSource {
  @override
  Future<List<Topic>?> group(List<String> names) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.postUrl(Uri.parse(relayUrl));
      req.headers.contentType = ContentType.json;
      if (relayToken.isNotEmpty) req.headers.set('x-loopseen-token', relayToken);
      req.add(utf8.encode(jsonEncode({'names': names})));
      final res = await req.close().timeout(const Duration(seconds: 20));
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return null;
      final t = (jsonDecode(body) as Map<String, dynamic>)['topics'];
      return t == null ? null : cleanTopics(t, names.length);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

/// 받은 묶음 검사: 번호는 0..[n) 안, 서로 안 겹침, 둘 이상, 이름은 24자까지. 이상한 것은 버림
List<Topic> cleanTopics(Object? raw, int n) {
  if (raw is! List) return const [];
  final used = <int>{};
  final out = <Topic>[];
  for (final t in raw) {
    if (t is! Map) continue;
    final name = t['name'], items = t['items'];
    if (name is! String || items is! List) continue;
    final clean = name.replaceAll(RegExp(r'\s+'), ' ').trim();
    final idx = <int>{for (final i in items) if (i is int && i >= 0 && i < n && !used.contains(i)) i}.toList()..sort();
    if (clean.isEmpty || clean.length > 24 || idx.length < 2) continue;
    used.addAll(idx);
    out.add((name: clean, items: idx));
  }
  return out;
}

/// 캐시 열쇠: 보낸 이름들 (보낸 순서 그대로 — 번호가 순서에 달려 있음)
String topicsKey(List<String> names) => names.join('\n');

String encodeTopics(List<Topic> topics) => jsonEncode([for (final t in topics) {'name': t.name, 'items': t.items}]);
