// 개발용: 폰 DB에서 뽑은 행(JSON)으로 앱과 같은 묶기를 돌려 묶음 결과를 JSON으로 씀.
// 정답 라벨과 비교(정밀도·재현율)는 PC에서 따로. 제목이 들어 있는 입력·출력 파일은 저장소에 넣지 않음.
// 입력: task_service와 같은 행 [{id, ts, pkg, title, author, domain, summary, vec}] (시간순)
// 사용: dart run tool/cluster_eval.dart <rows.json> <out.json> [기준값 ...] [author=0.3] [site=24(시간)] [short=0] [old=1]
//   old=1: 11-09 전 방식 (제목 정리·잘린 캡션 합치기 없음, 피드·찾아본 것 한데, 세션 가산 없음)
// 출력: {기준값: {ms, items: [[ids...] per item], groups: [[item index...]]}}
import 'dart:convert';
import 'dart:io';

import 'package:loopseen/logic/clustering.dart';

void main(List<String> args) {
  final rows = (jsonDecode(File(args[0]).readAsStringSync()) as List).cast<Map<String, Object?>>();
  final opts = {for (final a in args.skip(2).where((a) => a.contains('='))) a.split('=')[0]: double.parse(a.split('=')[1])};
  final old = (opts['old'] ?? 0) > 0;
  List<double> vecOf(Map<String, Object?> r) => (r['vec'] as List).map((v) => (v as num).toDouble()).toList();
  final items = old ? _oldItems(rows, vecOf) : buildClusterItems(rows, vecOf);
  final nums = args.skip(2).where((a) => !a.contains('=')).map(double.parse).toList();
  final ths = nums.isEmpty ? [const ClusterConfig().threshold] : nums;
  final out = <String, Object>{};
  for (final th in ths) {
    final sw = Stopwatch()..start();
    final groups = clusterTasks(items,
        cfg: ClusterConfig(
            threshold: th,
            bonusAuthor: opts['author'] ?? const ClusterConfig().bonusAuthor,
            splitIntent: !old,
            shortNounSession: (opts['short'] ?? 1) != 0,
            siteWindow: Duration(minutes: ((opts['site'] ?? 24) * 60).round())));
    out['$th'] = {'ms': sw.elapsedMilliseconds, 'items': [for (final i in items) i.ids], 'groups': groups};
  }
  File(args[1]).writeAsStringSync(jsonEncode(out));
  stdout.writeln('rows=${rows.length} items=${items.length} thresholds=$ths');
}

// 11-09 전: 원래 제목 그대로 같은 제목만 합침
List<ClusterItem> _oldItems(List<Map<String, Object?>> rows, List<double> Function(Map<String, Object?>) vecOf) {
  final by = <String, ClusterItem>{};
  for (final r in rows) {
    final t = r['title'] as String;
    final ts = DateTime.fromMillisecondsSinceEpoch(r['ts'] as int);
    final hit = by[t];
    if (hit != null) {
      hit.ids.add(r['id'] as int);
      hit.seen.add(ts);
      continue;
    }
    by[t] = ClusterItem(
        ids: [r['id'] as int], first: ts, pkg: r['pkg'] as String, title: t, author: r['author'] as String?,
        domain: r['domain'] as String?, vec: vecOf(r), seen: [ts], summary: r['summary'] as String?);
  }
  return by.values.toList();
}
