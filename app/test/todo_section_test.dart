import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/data/todo_repository.dart';
import 'package:loopseen/ui/todo_detail_screen.dart';
import 'package:loopseen/ui/todo_section.dart';

Todo _t(int id, String phrase, {String state = 'seen'}) =>
    Todo(id: id, phrase: phrase, ts: DateTime(2026, 11, 11, 21, 40).millisecondsSinceEpoch, state: state);

Widget _app(Widget w) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: w)));

void main() {
  final now = DateTime(2026, 11, 11, 22);

  testWidgets('빈 목록이어도 칸은 두고 남은 할 일 없음, 전체 할 일 버튼 유지', (tester) async {
    var all = 0;
    await tester.pumpWidget(_app(TodoSection(
        items: const [], onDone: (_) {}, onDismiss: (_) {}, onOpenTask: (_) {}, onAll: () => all++, now: now)));
    expect(find.text('말해 놓은 일'), findsOneWidget);
    expect(find.text('남은 할 일 없음'), findsOneWidget);
    await tester.tap(find.text('전체 할 일'));
    expect(all, 1);
  });

  testWidgets('new 항목에 새로 잡힘, seen에는 없음', (tester) async {
    await tester.pumpWidget(_app(TodoSection(
        items: [_t(1, '레포트 내기', state: 'new'), _t(2, '약 먹기')],
        onDone: (_) {},
        onDismiss: (_) {},
        onOpenTask: (_) {},
        now: now)));
    expect(find.text('말해 놓은 일'), findsOneWidget);
    expect(find.textContaining('새로 잡힘'), findsOneWidget);
  });

  testWidgets('줄을 누르면 onOpen(했음 아님), 체크 버튼만 onDone, 밀면 onDismiss', (tester) async {
    final done = <int>[], dismissed = <int>[], opened = <int>[];
    await tester.pumpWidget(_app(TodoSection(
        items: [_t(1, '레포트 내기'), _t(2, '약 먹기')],
        onDone: done.add,
        onDismiss: dismissed.add,
        onOpenTask: (_) {},
        onOpen: opened.add,
        now: now)));
    await tester.tap(find.text('레포트 내기'));
    expect(done, isEmpty);
    expect(opened, [1]);
    await tester.tap(find.byTooltip('했음').first);
    expect(done, [1]);
    await tester.drag(find.text('약 먹기'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(dismissed, [2]);
  });

  testWidgets('전체 할 일 버튼은 onAll', (tester) async {
    var all = 0;
    await tester.pumpWidget(_app(TodoSection(
        items: [_t(1, '레포트 내기')], onDone: (_) {}, onDismiss: (_) {}, onOpenTask: (_) {}, onAll: () => all++, now: now)));
    await tester.tap(find.text('전체 할 일'));
    expect(all, 1);
  });

  testWidgets('상세: 열린 할 일은 했음·치우기, 고른 값을 돌려줌', (tester) async {
    String? got;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => got = await Navigator.of(c).push<String>(
              MaterialPageRoute(builder: (_) => TodoDetailScreen(todo: _t(1, '레포트 내기'), now: now))),
          child: const Text('go'),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('레포트 내기'), findsOneWidget);
    expect(find.text('다시 남은 일로'), findsNothing);
    await tester.tap(find.text('했음'));
    await tester.pumpAndSettle();
    expect(got, 'done');
  });

  testWidgets('상세: 끝난 할 일은 다시 남은 일로만', (tester) async {
    await tester.pumpWidget(MaterialApp(home: TodoDetailScreen(todo: _t(1, '레포트 내기', state: 'done'), now: now)));
    expect(find.text('다시 남은 일로'), findsOneWidget);
    expect(find.textContaining('치우기'), findsNothing);
  });

  testWidgets('연결 작업이 있으면 작업 보기', (tester) async {
    final opened = <int>[];
    await tester.pumpWidget(_app(TodoSection(
        items: [_t(1, '레포트 내기'), _t(2, '약 먹기')],
        links: const {1: '산업안전 과제'},
        onDone: (_) {},
        onDismiss: (_) {},
        onOpenTask: opened.add,
        now: now)));
    expect(find.text('작업 보기'), findsOneWidget);
    await tester.tap(find.text('작업 보기'));
    expect(opened, [1]);
  });
}
