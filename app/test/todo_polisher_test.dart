import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/data/capture_repository.dart';
import 'package:loopseen/data/todo_repository.dart';
import 'package:loopseen/logic/todo_polisher.dart';

class _Prefs extends CaptureRepository {
  final map = <String, String>{};
  @override
  Future<String?> pref(String key) async => map[key];
  @override
  Future<void> setPref(String key, String value) async => map[key] = value;
}

class _FakeRepo implements TodoRepository {
  final todos = <Todo>[];
  final polished = <int, String>{};
  @override
  Future<List<Todo>> active({int days = 14}) async => todos.where((t) => t.polished == null && !polished.containsKey(t.id)).toList();
  @override
  Future<void> setPolished(int id, String text) async => polished[id] = text;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Source implements PolishSource {
  final calls = <String>[];
  final Map<String, String?> answers;
  _Source(this.answers);
  @override
  Future<String?> polish(String phrase) async {
    calls.add(phrase);
    return answers[phrase];
  }
}

Todo _t(int id, String phrase, {String? polished}) =>
    Todo(id: id, phrase: phrase, ts: id, state: 'new', polished: polished);

void main() {
  late _FakeRepo repo;
  late _Prefs prefs;
  setUp(() {
    repo = _FakeRepo();
    prefs = _Prefs();
  });

  test('기본 꺼짐, 꺼져 있으면 source 호출 0번', () async {
    repo.todos.add(_t(1, '민수한테 연락해야 해'));
    final src = _Source({'민수한테 연락해야 해': '민수에게 연락하기'});
    final p = TodoPolisher(repo, src, prefs);
    expect(await p.enabled(), false);
    expect(await p.polishNew(), 0);
    expect(src.calls, isEmpty);
    expect(repo.polished, isEmpty);
  });

  test('켜면 polished 저장, 이미 다듬은 것은 건너뜀', () async {
    repo.todos.addAll([_t(1, 'a 해야 해'), _t(2, 'b 해야 해', polished: 'b하기')]);
    final src = _Source({'a 해야 해': 'a하기'});
    final p = TodoPolisher(repo, src, prefs);
    await p.setEnabled(true);
    expect(await p.enabled(), true);
    expect(await p.polishNew(), 1);
    expect(repo.polished, {1: 'a하기'});
    expect(src.calls, ['a 해야 해']);
    await p.setEnabled(false);
    expect(await p.enabled(), false);
  });

  test('source가 null이면 원래 문구 유지, 나머지는 계속', () async {
    repo.todos.addAll([_t(1, '실패'), _t(2, '성공')]);
    final p = TodoPolisher(repo, _Source({'실패': null, '성공': '성공하기'}), prefs);
    await p.setEnabled(true);
    expect(await p.polishNew(), 1);
    expect(repo.polished, {2: '성공하기'});
  });

  test('한 번에 최대 8개', () async {
    for (var i = 1; i <= 10; i++) {
      repo.todos.add(_t(i, 'p$i'));
    }
    final src = _Source({for (var i = 1; i <= 10; i++) 'p$i': 'q$i'});
    final p = TodoPolisher(repo, src, prefs);
    await p.setEnabled(true);
    expect(await p.polishNew(), 8);
    expect(src.calls.length, 8);
  });

  test('예외를 던져도 건너뜀', () async {
    repo.todos.addAll([_t(1, 'x'), _t(2, 'y')]);
    final p = TodoPolisher(repo, _ThrowSource(), prefs);
    await p.setEnabled(true);
    expect(await p.polishNew(), 1);
    expect(repo.polished, {2: 'ok'});
  });

  test('cleanPolished: 따옴표·마침표 정리, 너무 길면 null', () {
    expect(cleanPolished('"민수에게 연락하기."'), '민수에게 연락하기');
    expect(cleanPolished('  '), isNull);
    expect(cleanPolished('가' * 25), isNull);
  });
}

class _ThrowSource implements PolishSource {
  @override
  Future<String?> polish(String phrase) async {
    if (phrase == 'x') throw Exception('boom');
    return 'ok';
  }
}
