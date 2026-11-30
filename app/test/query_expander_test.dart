import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/data/capture_repository.dart';
import 'package:loopseen/logic/query_expander.dart';

class _Repo extends CaptureRepository {
  final prefs = <String, String>{};
  @override
  Future<String?> pref(String key) async => prefs[key];
  @override
  Future<void> setPref(String key, String value) async => prefs[key] = value;
}

class _Source implements ExpandSource {
  List<String>? reply;
  final asked = <String>[];
  _Source(this.reply);
  @override
  Future<List<String>?> terms(String query) async {
    asked.add(query);
    return reply;
  }
}

void main() {
  test('기본은 꺼짐, 꺼져 있거나 서버 없으면 안 물어봄', () async {
    final s = _Source(['Anthropic']);
    final repo = _Repo();
    expect(await QueryExpander(repo, source: s, configured: true).expand('엔트로픽'), isEmpty);
    await repo.setPref(expandPrefKey, '1');
    expect(await QueryExpander(repo, source: s, configured: false).expand('엔트로픽'), isEmpty);
    expect(s.asked, isEmpty);
  });

  test('켜면 넓히고, 같은 말은 다시 안 물어봄, 원래 말·중복은 뺌', () async {
    final s = _Source(['Anthropic', ' anthropic ', '클로드', '엔트로픽', '']);
    final e = QueryExpander(_Repo(), source: s, configured: true);
    await e.setEnabled(true);
    expect(await e.expand(' 엔트로픽 '), ['Anthropic', '클로드']);
    await e.expand('엔트로픽');
    expect(s.asked, ['엔트로픽']);
  });

  test('실패는 빈 목록이고 다음엔 다시 물어봄, /명령·빈 말은 안 보냄, 60자까지만', () async {
    final s = _Source(null);
    final e = QueryExpander(_Repo(), source: s, configured: true);
    await e.setEnabled(true);
    expect(await e.expand('a'), isEmpty);
    s.reply = ['b'];
    expect(await e.expand('a'), ['b']);
    s.asked.clear();
    await e.expand('/eval');
    await e.expand('  ');
    expect(s.asked, isEmpty);
    await e.expand('x' * 100);
    expect(s.asked.single.length, 60);
  });
}
