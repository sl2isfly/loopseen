// 폰 없이 홈 화면 모양을 PNG로 뽑아 보는 미리보기 (지어낸 데이터). 평소 `flutter test`엔 안 걸림(test/ 밖).
//   flutter test tool/home_preview_test.dart
// 결과: build/home_preview_light.png, build/home_preview_dark.png
// 글꼴은 이 PC의 맑은 고딕을 씀(폰은 폰 글꼴이라 글자 폭이 조금 다름). 글꼴이 없으면 건너뜀.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/data/todo_repository.dart';
import 'package:loopseen/logic/clustering.dart';
import 'package:loopseen/logic/recommend.dart';
import 'package:loopseen/logic/task_service.dart';
import 'package:loopseen/logic/unfinished.dart';
import 'package:loopseen/ui/home_parts.dart';
import 'package:loopseen/ui/parts.dart';
import 'package:loopseen/ui/todo_detail_screen.dart';
import 'package:loopseen/ui/todo_section.dart';
import 'package:loopseen/ui/tokens.dart';

const _yt = 'com.google.android.youtube', _chrome = 'com.android.chrome', _ig = 'com.instagram.android';
final _now = DateTime(2026, 11, 30, 9, 41);

ClusterItem _item(String pkg, String title, {String? author, String? domain, String? summary, int hoursAgo = 12}) =>
    ClusterItem(
      ids: [title.hashCode],
      first: _now.subtract(Duration(hours: hoursAgo)),
      pkg: pkg,
      title: title,
      author: author,
      domain: domain,
      vec: const [],
      summary: summary,
    );

Unfinished _u(List<ClusterItem> items, {String? name, double? progress, int hoursAgo = 12}) {
  final t = TaskGroup(items.first.title, items)..name = name;
  final last = _now.subtract(Duration(hours: hoursAgo));
  return Unfinished(
    t,
    TaskSignals(
      dwell: const Duration(minutes: 8),
      visits: 2,
      days: {DateTime(last.year, last.month, last.day)},
      last: last,
      titles: items.length,
      progress: progress,
    ),
    0.8,
    null,
  );
}

TaskRec _rec(String pkg, String title, Unfinished of, {String? author, String? domain, required int daysAgo}) => TaskRec(
      Rec(
        RecDoc(
            id: title.hashCode,
            ts: _now.subtract(Duration(days: daysAgo)),
            pkg: pkg,
            title: title,
            author: author,
            domain: domain,
            vec: Float32List(0)),
        0.4,
        of.task.items.first,
      ),
      of.task,
    );

Future<void> _font(String family, List<String> paths) async {
  final l = FontLoader(family);
  for (final p in paths) {
    final f = File(p);
    if (f.existsSync()) l.addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
  }
  await l.load();
}

Widget _todoDetail() => TodoDetailScreen(
      now: _now,
      todo: Todo(
          id: 1,
          phrase: '동아리 회비 보내기',
          ts: _now.subtract(const Duration(hours: 3)).millisecondsSinceEpoch,
          state: 'seen',
          src: 'com.kakao.talk',
          who: '컴공 1학년 과제 스터디 (가나다라마바사 모임)'),
    );

Widget _home(bool named) {
  final lead = named
      ? _u([
          _item(_yt, 'RTX 5070 Ti, 지금 사도 될까? 3주 써본 후기', author: '@benchnote', summary: '12분 40초 중 6분 28초'),
          _item(_chrome, 'DDR5 32GB 가격 비교', domain: 'example.com', hoursAgo: 30),
          _item(_chrome, '견적 게시판', domain: 'example.org', hoursAgo: 40),
        ], name: '컴퓨터 부품', progress: 0.51)
      : _u([
          _item(_yt, 'RTX 5070 Ti, 지금 사도 될까? 3주 써본 후기', author: '@benchnote', summary: '12분 40초 중 6분 28초'),
        ], progress: 0.51);
  final rest = [
    _u([_item(_chrome, '제주 3박 4일 동선 짜기', domain: 'example.com'), _item(_chrome, '제주 렌터카', domain: 'example.com')],
        name: '제주 여행 계획', hoursAgo: 20),
    _u([_item(_yt, '김치찌개 황금 레시피', author: '@집밥노트', summary: '9분 10초 중 5분 2초')], progress: 0.55, hoursAgo: 40),
    _u([_item(_ig, '겨울 코트 고르는 법 5가지', author: 'coat.daily')], hoursAgo: 30),
  ];
  final todos = [
    Todo(id: 1, phrase: '우유 사기', ts: _now.subtract(const Duration(hours: 3)).millisecondsSinceEpoch, state: 'new', src: 'com.kakao.talk'),
    Todo(id: 2, phrase: '과제 파일 보내기', ts: _now.subtract(const Duration(hours: 20)).millisecondsSinceEpoch, state: 'seen', src: 'com.instagram.android'),
  ];
  return Scaffold(
    appBar: AppBar(
      titleSpacing: T.pad,
      title: Text.rich(
        TextSpan(text: '룹시', children: [TextSpan(text: '.', style: TextStyle(color: T.accent))]),
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.6),
      ),
    ),
    body: ListView(padding: EdgeInsets.fromLTRB(T.pad, 10, T.pad, 36), children: [
      const Greeting('어제 보던 것,', second: '이어볼까요?'),
      const SizedBox(height: 18),
      const SearchPill(),
      const SizedBox(height: 20),
      LeadCard(u: lead, now: _now, onOpen: () {}, onDetail: () {}, onSnooze: () {}, onDismiss: () {}),
      const SizedBox(height: 22),
      Section(title: '더 이어볼 것', children: [
        for (final u in rest) ...[
          ResumeRow(u: u, now: _now, onOpen: () {}, onDetail: () {}),
          if (u != rest.last) const Hair(),
        ],
      ]),
      const SizedBox(height: 22),
      RecSection(now: _now, onOpen: (_) {}, recs: [
        _rec(_chrome, '그래픽카드 전력 소모 정리: 파워는 몇 W가 필요할까', lead, domain: 'example.net', daysAgo: 24),
        _rec(_yt, '제주 동쪽 하루 코스, 렌터카 없이 다니기', rest.first, author: '@tripnote', daysAgo: 40),
        _rec(_chrome, '우도 배 시간표', rest.first, domain: 'example.com', daysAgo: 17),
      ]),
      const SizedBox(height: 22),
      TodoSection(items: todos, onDone: (_) {}, onDismiss: (_) {}, onOpen: (_) {}, onAll: () {}, now: _now),
    ]),
  );
}

void main() {
  const malgun = [r'C:\Windows\Fonts\malgun.ttf', r'C:\Windows\Fonts\malgunbd.ttf'];
  final skip = !File(malgun.first).existsSync();

  for (final (name, dark, named) in [('light', false, true), ('dark', true, true), ('single', false, false), ('todo', false, false)]) {
    testWidgets('홈 미리보기 $name', skip: skip, (tester) async {
      final flutter = Platform.environment['FLUTTER_ROOT'] ?? '';
      debugDisableShadows = false; // 테스트에선 그림자가 단색 덩어리로 그려짐
      await tester.runAsync(() async {
        await _font('Roboto', malgun);
        await _font('FlutterTest', malgun); // 글꼴 이름을 안 준 글자(버튼·앱바)의 테스트 기본 글꼴
        await _font('Ahem', malgun);
        await _font('MaterialIcons', ['$flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf']);
      });
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1080, 4500); // 폭 360dp(S25), 세로는 길게 해서 전체를 한 장에
      addTearDown(tester.view.reset);
      T.dark = dark;
      addTearDown(() => T.dark = false);
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: T.theme(dark), home: name == 'todo' ? _todoDetail() : _home(named)),
      ));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('build/home_preview_$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
      });
      debugDisableShadows = true;
    });
  }
}
