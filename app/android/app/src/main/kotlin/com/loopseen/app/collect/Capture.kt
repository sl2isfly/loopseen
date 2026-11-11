package com.loopseen.app.collect

// 한 번 수집된 화면. 원문은 담지 않고 제목·짧은 요약만.
data class Capture(
    val pkg: String,
    val title: String?,
    val summary: String?,
    val author: String?,
    val domain: String?,
    val ts: Long,
    // 캡션을 못 찾아 "작성자 게시물"처럼 임시로 붙인 제목 (DB에는 안 남음, 중복 판정용)
    val provisional: Boolean = false,
    // 브라우저 페이지 주소 ("도메인/경로", ?쿼리·#위치 뺌). 기기 안에만, "열기"로 그 페이지에 바로 가려고
    val url: String? = null,
)

// 접근성 트리를 순서대로 펼친 노드 하나. 앱별 규칙은 이 리스트만 본다(안드로이드 의존 없음 → JVM 테스트 가능).
data class Node(
    val text: String?,
    val desc: String?,
    val id: String?,
    val cls: String?,
    val depth: Int,
    // 화면에 실제로 보이는지 (인스타 릴스처럼 다음 화면을 미리 만들어 두는 앱 때문에 필요)
    val visible: Boolean = true,
    // 화면 좌우 좌표 (카톡 말풍선 내 것/상대 것 판정용). 모르면 -1
    val left: Int = -1,
    val right: Int = -1,
) {
    /** 패키지 접두어를 뺀 뷰 ID (예: "com.android.chrome:id/url_bar" → "url_bar") */
    val shortId: String? get() = id?.substringAfter(":id/")
}

object Apps {
    const val KAKAO = "com.kakao.talk"

    // 글자는 저장 전에 버리고 앱 이름+시간만 남기는 앱 (대화, 금융, 인증)
    // 예외: 카톡 인앱 브라우저 화면은 웹 페이지로 수집 (CollectorService 참고)
    val sensitive = setOf(
        KAKAO,
        "com.kbstar.kbbank", "com.shinhan.sbanking", "viva.republica.toss",
        "com.kakaobank.channel", "com.nhnent.payapp",
        "com.google.android.apps.authenticator2",
    )

    // 패키지 이름도 안 남기는 앱 (잡음)
    val ignored = setOf(
        "com.android.systemui", "com.sec.android.app.launcher", "com.samsung.android.honeyboard",
        "com.google.android.inputmethod.latin", "com.loopseen.app", "android",
    )
}
