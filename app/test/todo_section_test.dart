import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/data/todo_repository.dart';
import 'package:loopseen/ui/todo_section.dart';

Todo _t(int id, String phrase, {String state = 'seen'}) =>
    Todo(id: id, phrase: phrase, ts: DateTime(2026, 11, 11, 21, 40).millisecondsSinceEpoch, state: state);

Widget _app(Widget w) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: w)));

void main() {
  final now = DateTime(2026, 11, 11, 22);

  testWidgets('빈 목록이면 아무것도 안 그림', (tester) async {
    await tester.pumpWidget(_app(TodoSection(items: const [], onDone: (_) {}, onDismiss: (_) {}, onOpenTask: (_) {}, now: now)));
    expect(find.text('말해 놓은 일'), findsNothing);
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

  testWidgets('누르면 onDone, 밀면 onDismiss', (tester) async {
    final done = <int>[], dismissed = <int>[];
    await tester.pumpWidget(_app(TodoSection(
        items: [_t(1, '레포트 내기'), _t(2, '약 먹기')],
        onDone: done.add,
        onDismiss: dismissed.add,
        onOpenTask: (_) {},
        now: now)));
    await tester.tap(find.text('레포트 내기'));
    expect(done, [1]);
    await tester.drag(find.text('약 먹기'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(dismissed, [2]);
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
