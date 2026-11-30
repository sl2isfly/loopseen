import '../data/capture.dart';
import 'clustering.dart';
import 'unfinished.dart';

/// 수집 기록에서 무엇을 볼지. 거르기만 하고 지우지 않음.
enum RecordView {
  sought('찾아본 것'), // 크롬·네이버·카톡 링크·2분 넘는 유튜브
  feed('스친 것'), // 쇼츠·릴스·피드
  all('전체');

  final String label;
  const RecordView(this.label);
}

/// [rows]는 최근순. 전체가 아니면 제목 없는 행·임시/도메인만 제목을 빼고 같은 제목은 가장 최근 것만.
List<Capture> filterRecords(List<Capture> rows, RecordView view, {int limit = 200}) {
  if (view == RecordView.all) return rows.take(limit).toList();
  final seen = <String>{};
  final out = <Capture>[];
  for (final c in rows) {
    final t = c.title?.trim();
    if (t == null || t.isEmpty || isWeakTitle(t, c.domain)) continue;
    if (soughtOut(c.pkg, c.summary) != (view == RecordView.sought)) continue;
    if (!seen.add('${c.pkg}|$t')) continue;
    out.add(c);
    if (out.length == limit) break;
  }
  return out;
}
