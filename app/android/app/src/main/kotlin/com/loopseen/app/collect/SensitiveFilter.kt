package com.loopseen.app.collect

// 민감 앱이면 글자를 전부 버리고 앱+시간만 남긴다.
// browserScreen: 카톡 인앱 브라우저처럼 민감 앱 안의 웹 페이지 화면이라고 서비스가 확인한 경우만 true
class SensitiveFilter(private val sensitive: Set<String>) {
    fun apply(c: Capture, browserScreen: Boolean = false): Capture =
        if (c.pkg in sensitive && !browserScreen) c.copy(title = null, summary = null, author = null, domain = null, url = null) else c
}

sealed interface Decision {
    data object Insert : Decision
    data object Skip : Decision
    data class Update(val id: Long) : Decision
}

// 중복 판정. 실기기에서 본 경우:
// - 같은 화면이 3초마다 다시 들어옴 / 카톡 갔다 오면 같은 게시물이 또 저장됨 → 같은 앱+제목은 10분 안이면 건너뜀
// - 인스타 피드는 헤더가 먼저 보이고 캡션이 나중에 보임 → "작성자 게시물"(임시) 행을 1분 안에 같은 작성자 캡션으로 덮어씀
class Deduper(private val windowMs: Long = 10 * 60_000L, private val upgradeMs: Long = 60_000L) {
    private data class Saved(val id: Long, val c: Capture)
    private val recent = ArrayDeque<Saved>()
    private var last: Capture? = null

    fun decide(c: Capture): Decision {
        recent.removeAll { c.ts - it.c.ts > windowMs }
        // 민감 앱처럼 제목이 없으면 바로 직전과만 비교
        if (c.title == null) return if (last?.pkg == c.pkg && last?.title == null) Decision.Skip else Decision.Insert
        if (recent.any { it.c.pkg == c.pkg && it.c.title == c.title }) return Decision.Skip
        val sameAuthor = recent.lastOrNull()?.takeIf {
            c.author != null && it.c.pkg == c.pkg && it.c.author == c.author && c.ts - it.c.ts <= upgradeMs
        }
        if (sameAuthor != null) {
            if (c.provisional) return Decision.Skip
            if (sameAuthor.c.provisional) return Decision.Update(sameAuthor.id)
        }
        return Decision.Insert
    }

    fun saved(c: Capture, id: Long, replaced: Long? = null) {
        if (replaced != null) recent.removeAll { it.id == replaced }
        if (c.title != null) recent.addLast(Saved(id, c))
        last = c
    }
}
