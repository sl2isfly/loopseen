/// 수집된 화면 한 건. Kotlin 수집기가 `captures` 테이블에 쓴 행.
class Capture {
  final int id;
  final String pkg;
  final String? title;
  final String? summary;
  final String? author;
  final String? domain;
  final DateTime ts;
  /// 브라우저 페이지 주소 ("도메인/경로", 쿼리 없음). 기기 안에만
  final String? url;

  const Capture({
    required this.id,
    required this.pkg,
    this.title,
    this.summary,
    this.author,
    this.domain,
    required this.ts,
    this.url,
  });

  factory Capture.fromRow(Map<String, Object?> row) => Capture(
        id: row['id'] as int,
        pkg: row['pkg'] as String,
        title: row['title'] as String?,
        summary: row['summary'] as String?,
        author: row['author'] as String?,
        domain: row['domain'] as String?,
        ts: DateTime.fromMillisecondsSinceEpoch(row['ts'] as int),
        url: row['url'] as String?,
      );
}
