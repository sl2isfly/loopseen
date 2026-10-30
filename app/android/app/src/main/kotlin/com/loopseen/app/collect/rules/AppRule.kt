package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Apps
import com.loopseen.app.collect.Capture
import com.loopseen.app.collect.Node

// 앱별 수집 규칙. 아는 화면(기사, 영상, 게시물)만 Capture를 만들고, 나머지(피드 홈, DM, 댓글, 검색)는 null.
interface AppRule {
    fun extract(pkg: String, nodes: List<Node>, ts: Long): Capture?
}

object Rules {
    private val byPkg: Map<String, AppRule> = mapOf(
        "com.android.chrome" to ChromeRule,
        "com.nhn.android.search" to NaverRule,
        "com.google.android.youtube" to YoutubeRule,
        "com.instagram.android" to InstagramRule,
        Apps.KAKAO to KakaoBrowserRule,
    )

    fun extract(pkg: String, nodes: List<Node>, ts: Long): Capture? =
        byPkg[pkg]?.extract(pkg, nodes, ts)
}

internal const val TITLE_MAX = 100
internal const val SUMMARY_MAX = 120

internal fun String.cut(max: Int) = trim().take(max)
