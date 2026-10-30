// 개발용: 폰 DB에서 뽑은 묶기 입력(JSON)에 앱과 같은 clusterTasks를 돌려 묶음 결과를 JSON으로 씀.
// 정답 라벨과 비교(정밀도·재현율)는 PC에서 따로. 제목이 들어 있는 입력·출력 파일은 저장소에 넣지 않음.
// 사용: dart run tool/cluster_eval.dart <items.json> <out.json> [기준값 ...] [author=0.2]
import 'dart:convert';
import 'dart:io';

import 'package:loopseen/logic/clustering.dart';

void main(List<String> args) {
  final raw = jsonDecode(File(args[0]).readAsStringSync()) as List;
  final items = [
    for (final r in raw)
      ClusterItem(
        ids: (r['ids'] as List).cast<int>(),
        first: DateTime.fromMillisecondsSinceEpoch(r['ts'] as int),
        pkg: r['pkg'] as String,
        title: r['title'] as String,
        author: r['author'] as String?,
        domain: r['domain'] as String?,
        vec: (r['vec'] as List).map((v) => (v as num).toDouble()).toList(),
      ),
  ];
  final opts = {for (final a in args.skip(2).where((a) => a.contains('='))) a.split('=')[0]: double.parse(a.split('=')[1])};
  final nums = args.skip(2).where((a) => !a.contains('=')).map(double.parse).toList();
  final ths = nums.isEmpty ? [0.25] : nums;
  final out = <String, Object>{};
  for (final th in ths) {
    final sw = Stopwatch()..start();
    final groups = clusterTasks(items, cfg: ClusterConfig(threshold: th, bonusAuthor: opts['author'] ?? const ClusterConfig().bonusAuthor));
    out['$th'] = {'ms': sw.elapsedMilliseconds, 'groups': groups};
  }
  File(args[1]).writeAsStringSync(jsonEncode(out));
  stdout.writeln('items=${items.length} thresholds=$ths');
}
