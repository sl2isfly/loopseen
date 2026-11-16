package com.loopseen.app.collect.todo

// todos 표 판정 (SQL 밖에서 따로 테스트할 수 있게 분리). 대화 글자는 phrase(짧은 문구)만 다룸.
object TodoDbLogic {
    const val DEDUP_WINDOW_MS = 24L * 60 * 60 * 1000

    // 같은 문구의 가장 최근 시각이 ts-24h 이내면 중복
    fun isDuplicate(latestSameTs: Long?, ts: Long): Boolean =
        latestSameTs != null && latestSameTs >= ts - DEDUP_WINDOW_MS

    // 중복이라 새 행을 안 만들 때: 같은 문구의 가장 최근 행이 아직 열려 있으면(new|seen) 그 시각을 지금으로.
    // 다시 말한 일이 완료 창(10분) 안에 들어와야 "샀어"가 그 행을 지운다(S25 11-11 실측).
    fun refreshOnDuplicate(latestState: String?): Boolean = latestState == "new" || latestState == "seen"

    data class Row(val id: Long, val ts: Long, val state: String)

    // since 이후의 new|seen 중 가장 최근 1개 (ts 같으면 id 큰 것)
    fun pickRecentOpen(rows: List<Row>, since: Long): Long? =
        rows.filter { it.ts >= since && (it.state == "new" || it.state == "seen") }
            .maxWithOrNull(compareBy<Row>({ it.ts }, { it.id }))?.id
}
