import '../data/capture.dart';
import 'clustering.dart';
import 'unfinished.dart';

/// 기록 화면이 한 번에 읽는 행 수 (최근 것부터)
const recordCap = 3000;

/// 기록 화면의 한 보기(찾아본 것/스친 것/전체)에 보이는 줄 수. 그보다 오래된 건 검색으로만 찾을 수 있음 → 설정 문구도 이 값을 씀
const recordShown = 200;

/// 수집 기록에서 무엇을 볼지. 거르기만 하고 지우지 않음.
enum RecordView {
  sought('찾아본 것'), // 크롬·네이버·카톡 링크·2분 넘는 유튜브
  feed('스친 것'), // 쇼츠·릴스·피드
  all('전체');

  final String label;
  const RecordView(this.label);
}

/// [rows]는 최근순. 전체가 아니면 제목 없는 행·임시/도메인만 제목을 빼고 같은 제목은 가장 최근 것만.
List<Capture> filterRecords(List<Capture> rows, RecordView view, {int limit = recordShown}) {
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
