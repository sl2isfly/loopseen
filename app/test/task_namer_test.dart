import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/logic/clustering.dart';
import 'package:loopseen/logic/task_namer.dart';

ClusterItem item(String title, {int views = 1, int minute = 0, String? domain}) {
  final t = DateTime(2026, 10, 30, 12).add(Duration(minutes: minute));
  return ClusterItem(
    ids: List.generate(views, (i) => title.hashCode + i),
    first: t,
    pkg: 'yt',
    title: title,
    domain: domain,
    vec: const [1.0],
  );
}

void main() {
  test('보낼 제목: 약한 제목 빼고 많이 본 것 → 최근 것, 5개까지', () {
    final items = [
      item('junhanjunhwan 게시물'), // 임시 제목
      item('velog.io', domain: 'velog.io'), // 도메인만
      item('Flutter 상태 관리 정리', minute: 1),
      item('Riverpod 입문', views: 3),
      item('Provider vs Bloc 비교', minute: 5),
      item('위젯 생명주기', minute: 2),
      item('setState 언제 쓰나', minute: 3),
      item('Dart isolate 사용법', minute: 4),
    ];
    expect(namingTitles(items), [
      'Riverpod 입문',
      'Provider vs Bloc 비교',
      'Dart isolate 사용법',
      'setState 언제 쓰나',
      '위젯 생명주기',
    ]);
  });

  test('보낼 제목: 긴 제목은 80자에서 자르고 같은 건 한 번만', () {
    final long = '가' * 120;
    final t = namingTitles([item(long), item('$long 다른 끝')]);
    expect(t, ['가' * 80]);
  });

  test('캐시 열쇠는 순서와 무관', () {
    expect(namingKey(['b', 'a']), namingKey(['a', 'b']));
  });

  test('모델 답 정리', () {
    expect(cleanName('Flutter 상태 관리'), 'Flutter 상태 관리');
    expect(cleanName('"아시아나 유실물 찾기".'), '아시아나 유실물 찾기');
    expect(cleanName('**K-pop 쇼츠**\n설명: 여러 영상'), 'K-pop 쇼츠');
    expect(cleanName('작업 이름: 디저트 맛집'), '디저트 맛집');
    expect(cleanName('  '), isNull);
    expect(cleanName('이 제목들은 모두 서로 다른 주제라서 하나의 이름으로 묶기 어렵습니다'), isNull); // 이름이 아니라 설명
  });

  group('서버 호출 (가짜 서버)', () {
    late HttpServer server;
    late Map<String, dynamic> sent;
    late String key;
    void Function(HttpResponse) reply = (_) {};
    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        key = req.headers.value('x-api-key') ?? '';
        sent = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
        reply(req.response);
        await req.response.close();
      });
    });
    tearDown(() => server.close(force: true));
    ClaudeNameSource src() => ClaudeNameSource(url: 'http://127.0.0.1:${server.port}/v1/messages', apiKey: 'test-key');

    test('제목만 보내고 text 블록에서 이름을 꺼냄', () async {
      reply = (r) {
        r.write(jsonEncode({
          'stop_reason': 'end_turn',
          'content': [
            {'type': 'thinking', 'thinking': ''},
            {'type': 'text', 'text': '"Flutter 공부"'},
          ],
        }));
      };
      expect(await src().name(['Riverpod 입문', '위젯 생명주기']), 'Flutter 공부');
      expect(key, 'test-key');
      expect(sent['model'], 'claude-haiku-5-5');
      expect(sent['messages'][0]['content'], '- Riverpod 입문\n- 위젯 생명주기');
    });

    test('오류·거절이면 null (→ 대표 제목)', () async {
      reply = (r) {
        r
          ..statusCode = 401
          ..write('{"type":"error"}');
      };
      expect(await src().name(['a', 'b']), isNull);
      reply = (r) {
        r.write(jsonEncode({'stop_reason': 'refusal', 'content': []}));
      };
      expect(await src().name(['a', 'b']), isNull);
    });

    test('서버가 없으면 null', () async {
      final dead = ClaudeNameSource(url: 'http://127.0.0.1:1/v1/messages', apiKey: 'x');
      expect(await dead.name(['a', 'b']), isNull);
    });
  });

  group('중계 서버 (가짜 서버)', () {
    late HttpServer server;
    late Map<String, dynamic> sent;
    late String token, apiKey;
    void Function(HttpResponse) reply = (_) {};
    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        token = req.headers.value('x-loopseen-token') ?? '';
        apiKey = req.headers.value('x-api-key') ?? '';
        sent = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
        reply(req.response);
        await req.response.close();
      });
    });
    tearDown(() => server.close(force: true));
    RelayNameSource src() => RelayNameSource(url: 'http://127.0.0.1:${server.port}/', token: 't0k');

    test('제목만 보내고 키는 안 보냄', () async {
      reply = (r) => r.write(jsonEncode({'name': '"Flutter 공부"'}));
      expect(await src().name(['Riverpod 입문', '위젯 생명주기']), 'Flutter 공부');
      expect(sent.keys, ['titles']);
      expect(sent['titles'], ['Riverpod 입문', '위젯 생명주기']);
      expect(token, 't0k');
      expect(apiKey, '');
    });

    test('오류·빈 이름이면 null', () async {
      reply = (r) => r
        ..statusCode = 401
        ..write('{"error":"x"}');
      expect(await src().name(['a', 'b']), isNull);
      reply = (r) => r.write('{"name":null}');
      expect(await src().name(['a', 'b']), isNull);
    });
  });
}
