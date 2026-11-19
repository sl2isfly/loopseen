package com.loopseen.app.collect.todo

// todos 표 판정 (SQL 밖에서 따로 테스트할 수 있게 분리). 대화 글자는 phrase(짧은 문구)만 다룸.
object TodoDbLogic {
    const val DEDUP_WINDOW_MS = 24L * 60 * 60 * 1000

    // 같은 문구의 가장 최근 시각이 ts-24h 이내면 중복
    fun isDuplicate(latestSameTs: Long?, ts: Long): Boolean =
        latestSameTs != null && latestSameTs >= ts - DEDUP_WINDOW_MS

    // 중복이라 새 행을 안 만들 때: 같은 문구의 가장 최근 행이 아직 열려 있으면(new|seen) 그 시각을 지금으로.
    // 다시 말한 일이 닫기 창(24시간, 문구로 닫음) 안에 들어와야 "샀어"가 그 행을 지운다(S25 11-11 실측).
    fun refreshOnDuplicate(latestState: String?): Boolean = latestState == "new" || latestState == "seen"

    data class Row(val id: Long, val ts: Long, val state: String, val phrase: String)

    // 문구로 닫을 때 바꿀 수 있는 상태: 완료(done)·상대가 가져감(dismissed)
    fun validCloseState(state: String): Boolean = state == "done" || state == "dismissed"

    // 문구로 닫기: 그 문구들 중 since 이후 열린(new|seen) 행만. (WHERE, 인자)
    fun closeWhere(phrases: List<String>, since: Long): Pair<String, Array<String>> =
        "phrase IN (${phrases.joinToString(",") { "?" }}) AND ts >= ? AND state IN ('new','seen')" to
            (phrases + since.toString()).toTypedArray()

    // closeNear: 문구들 중 가장 최근 열린 행(newest) 기준 gap 안만. 열린 행이 없으면 since 그대로
    fun nearFloor(newest: Long?, since: Long, gap: Long): Long = if (newest == null) since else maxOf(since, newest - gap)

    // closeWhere와 같은 판정(테스트용)
    fun closes(row: Row, phrases: List<String>, since: Long): Boolean =
        row.phrase in phrases && row.ts >= since && (row.state == "new" || row.state == "seen")

    // closeNear와 같은 판정(테스트용): 닫힐 행 id
    fun closesNear(rows: List<Row>, phrases: List<String>, since: Long, gap: Long): List<Long> {
        val newest = rows.filter { closes(it, phrases, since) }.maxOfOrNull { it.ts }
        val floor = nearFloor(newest, since, gap)
        return rows.filter { closes(it, phrases, floor) }.map { it.id }
    }
}
