// 개발용: 백업 DB에서 뽑은 행(JSON)으로 앱과 같은 묶기·추천을 돌려 숫자만 찍음(제목은 안 찍음).
// "지금"을 마지막 기록 시각으로 두고, 최근 14일의 찾아본 것을 작업으로 묶은 뒤 그보다 오래된 기록에서 추천을 고름.
// 입력: [{id, ts, pkg, title, author, domain, summary, url, vec(base64 float32)}] 시간순. 입력 파일은 저장소에 넣지 않음.
// 사용: dart run tool/recommend_eval.dart <rows.json> [기준값 ...]
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:loopseen/logic/clustering.dart';
import 'package:loopseen/logic/recommend.dart';
import 'package:loopseen/logic/search_rank.dart' show bigrams;

void main(List<String> args) {
  final rows = (jsonDecode(File(args[0]).readAsStringSync()) as List).cast<Map<String, Object?>>();
  final ths = args.length > 1 ? args.skip(1).map(double.parse).toList() : [0.25, 0.30, 0.33, 0.36, 0.40, 0.45];
  final cache = <int, Float32List>{};
  List<double> vecOf(Map<String, Object?> r) =>
      cache[r['id'] as int] ??= base64Decode(r['vec'] as String).buffer.asFloat32List();
  final now = rows.last['ts'] as int;
  final cut = now - const Duration(days: 14).inMilliseconds;
  final recent = [for (final r in rows) if ((r['ts'] as int) >= cut) r];
  final older = [for (final r in rows) if ((r['ts'] as int) < cut) r];

  final items = buildClusterItems(recent, vecOf);
  final means = clusterMeans(items);
  final sought = [for (final i in items) if (deliberate(i)) i];
  final groups = clusterTasks(sought, means: means, only: true);
  final tasks = [for (final g in groups) [for (final k in g) sought[k]]];
  final sw = Stopwatch()..start();
  final pool = buildRecPool(older, vecOf, means, skip: {for (final i in items) i.title});
  final poolMs = sw.elapsedMilliseconds;
  stdout.writeln('rows=${rows.length} recent=${recent.length} older=${older.length} '
      'items=${items.length} sought=${sought.length} tasks=${tasks.length} '
      '(multi=${tasks.where((t) => t.length > 1).length}) pool=${pool.length} poolMs=$poolMs');

  // 후보가 하나도 없는 기준에서도 점수가 어디쯤인지: 작업마다 가장 가까운 후보의 점수
  final top = <double>[];
  for (final t in tasks) {
    final r = recommendFor(t, pool, means, cfg: const RecommendConfig(threshold: -1, perTask: 1));
    if (r.isNotEmpty) top.add(r.first.score);
  }
  top.sort();
  String q(double p) => top.isEmpty ? '-' : top[((top.length - 1) * p).round()].toStringAsFixed(3);
  stdout.writeln('best score per task: n=${top.length} p10=${q(0.1)} p50=${q(0.5)} p75=${q(0.75)} p90=${q(0.9)} max=${q(1)}');

  for (final th in ths) {
    var withRec = 0, total = 0, sameSite = 0, sameAuthor = 0, crossApp = 0, lexical = 0, shortNoun = 0, meaningOnly = 0;
    // 뜻 점수(작성자 가산 뺀 값) 구간별 개수와, 그중 한쪽 제목이 다른 쪽의 앞부분인 것(같은 글이 두 번 저장된 것)
    final bins = [0, 0, 0, 0], prefix = [0, 0, 0, 0];
    sw.reset();
    for (final t in tasks) {
      final recs = recommendFor(t, pool, means, cfg: RecommendConfig(threshold: th));
      if (recs.isEmpty) continue;
      withRec++;
      for (final r in recs) {
        total++;
        final a = r.near;
        final raw = r.score - ((a.author ?? '').isNotEmpty && a.author == r.doc.author ? const RecommendConfig().bonusAuthor : 0);
        final b = raw < 0.33 ? 0 : raw < 0.5 ? 1 : raw < 0.7 ? 2 : 3;
        bins[b]++;
        if (t.any((i) => samePrefix(i.title, r.doc.title))) prefix[b]++;
        if (siteOf(a.domain).isNotEmpty && siteOf(a.domain) == siteOf(r.doc.domain)) sameSite++;
        if ((a.author ?? '').isNotEmpty && a.author == r.doc.author) sameAuthor++;
        if (a.pkg != r.doc.pkg) crossApp++;
        if (isShortNoun(r.doc.title, r.doc.domain)) shortNoun++;
        // 글자 조각이 20% 넘게 겹치면 "글자로도 닮음" (뜻만 닮은 추천이 얼마나 되는지 보려고)
        final g = bigrams(r.doc.title), h = bigrams(a.title);
        final lex = g.isNotEmpty && g.where(h.contains).length / g.length >= 0.2;
        if (lex) lexical++;
        // 작성자도 사이트도 글자도 안 겹치고 뜻 점수로만 뽑힌 것 (맞는지 숫자로는 알 수 없는 부분)
        final site = siteOf(a.domain).isNotEmpty && siteOf(a.domain) == siteOf(r.doc.domain);
        if (!lex && !site && !((a.author ?? '').isNotEmpty && a.author == r.doc.author)) meaningOnly++;
      }
    }
    stdout.writeln('th=$th tasksWithRec=$withRec/${tasks.length} recs=$total sameSite=$sameSite sameAuthor=$sameAuthor '
        'crossApp=$crossApp lexical=$lexical meaningOnly=$meaningOnly shortNoun=$shortNoun ms=${sw.elapsedMilliseconds}\n'
        '   raw<0.33/0.5/0.7/0.93: $bins  prefixPairs: $prefix');
  }
}
