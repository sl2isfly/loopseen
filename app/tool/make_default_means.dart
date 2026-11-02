// 개발용: 실데이터 묶기 입력(JSON, 서로 다른 제목·검색용 벡터)에서 기본 평균 벡터를 만들어 lib/logic/default_means.dart로 씀.
// 제목이 적을 때(기록을 막 지운 뒤 등) 평균 빼기에 섞어 쓰는 값. 평균 하나라 제목 정보는 남지 않음. 입력 JSON은 저장소에 넣지 않음.
// 사용: dart run tool/make_default_means.dart <items.json>
import 'dart:convert';
import 'dart:io';

import 'package:loopseen/logic/clustering.dart';

void main(List<String> args) {
  final raw = jsonDecode(File(args[0]).readAsStringSync()) as List;
  List<double>? ko, other, all;
  var nKo = 0, nOther = 0, nAll = 0;
  List<double> add(List<double>? acc, List<double> v) {
    acc ??= List<double>.filled(v.length, 0);
    for (var d = 0; d < v.length; d++) {
      acc[d] += v[d];
    }
    return acc;
  }

  for (final r in raw) {
    final title = r['title'] as String;
    if (isWeakTitle(title, r['domain'] as String?)) continue;
    final v = (r['vec'] as List).map((x) => (x as num).toDouble()).toList();
    all = add(all, v);
    nAll++;
    if (isKorean(title)) {
      ko = add(ko, v);
      nKo++;
    } else {
      other = add(other, v);
      nOther++;
    }
  }
  String fmt(List<double> acc, int n) => acc.map((x) => (x / n).toStringAsPrecision(6)).join(',');
  File('lib/logic/default_means.dart').writeAsStringSync('''
// 생성 파일 (tool/make_default_means.dart). 2026-11-02 백업 실데이터의 약하지 않은 제목 평균 (검색용 벡터).
// 한글 $nKo개, 그 외 $nOther개, 전체 $nAll개. 제목이 적을 때 평균 빼기가 무너지지 않게 섞어 씀.
const defaultMeanKo = <double>[${fmt(ko!, nKo)}];
const defaultMeanOther = <double>[${fmt(other!, nOther)}];
const defaultMeanAll = <double>[${fmt(all!, nAll)}];
''');
  stdout.writeln('ko=$nKo other=$nOther all=$nAll');
}
