import 'package:flutter_test/flutter_test.dart';
import 'package:loopseen/data/capture.dart';

void main() {
  test('Capture.fromRow', () {
    final c = Capture.fromRow({
      'id': 1,
      'pkg': 'com.android.chrome',
      'title': 't',
      'summary': null,
      'author': null,
      'domain': 'a.com',
      'ts': 1700000000000,
    });
    expect(c.id, 1);
    expect(c.pkg, 'com.android.chrome');
    expect(c.title, 't');
    expect(c.summary, isNull);
    expect(c.domain, 'a.com');
    expect(c.ts, DateTime.fromMillisecondsSinceEpoch(1700000000000));
  });
}
