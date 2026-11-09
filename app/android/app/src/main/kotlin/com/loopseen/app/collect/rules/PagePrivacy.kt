package com.loopseen.app.collect.rules

// 웹 페이지 중 개인정보가 화면에 뜨는 곳 (11-09 실데이터: 지마켓 결제 페이지에서 받는 사람 이름·배송지 주소,
// 토스 인증 창 문구가 제목으로 저장됨).
// - 로그인·인증 페이지: 아예 저장 안 함 (볼 게 없고 이름·전화번호가 뜸)
// - 주문·결제·장바구니 페이지: 화면 글자는 안 읽고 "주문 중: 상품명"만. 상품명은 같은 사이트에서 직전에 본 상품 페이지 제목
// - 주문 완료 페이지: "주문 완료: 상품명"
internal object PagePrivacy {
    enum class Kind { NORMAL, AUTH, CHECKOUT, ORDER_DONE }

    private val authWords = setOf(
        "auth", "authenticate", "authentication", "cert", "certification", "login", "logon", "signin", "sign-in",
        "signup", "sign-up", "register", "join", "oauth", "oauth2", "sso", "verify", "verification", "password",
        "passwd", "account", "accounts", "nid", "identity", "otp", "2fa", "mfa",
    )
    private val checkoutWords = setOf(
        "checkout", "order", "orders", "ordersheet", "orderform", "payment", "payments", "pay", "cart", "basket",
        "purchase", "billing", "shipping", "delivery", "address", "addressbook",
    )
    private val doneWords = setOf("complete", "completed", "done", "finish", "finished", "success", "thanks", "thankyou", "confirmation", "result")
    private val tokenRe = Regex("""[^a-z0-9]+""")

    // 호스트 라벨·경로 마디를 하이픈·밑줄로 쪼갠 단어 ("i-auth.gmarket.co.kr" → i, auth, gmarket…, "/order-complete" → order, complete).
    // 기사 슬러그("/news/apple-pay-launch-in-korea")는 단어가 많아서 안 봄. 쿼리(?뒤)도 안 봄
    private const val SLUG_PARTS_MAX = 2
    private fun tokens(host: String, path: String): Set<String> {
        val out = HashSet<String>()
        for (label in host.lowercase().split('.')) { out += label; out += label.split(tokenRe) }
        for (seg in path.lowercase().substringBefore('?').substringBefore('#').split('/')) {
            val parts = seg.split(tokenRe).filter { it.isNotEmpty() }
            out += seg.substringBeforeLast('.') // "checkout.php" → checkout
            if (parts.size <= SLUG_PARTS_MAX) out += parts
        }
        out.remove("")
        return out
    }

    private val wikiRe = Regex("""^/(w|wiki)/""")

    fun kind(host: String, path: String = ""): Kind {
        if (wikiRe.containsMatchIn(path)) return Kind.NORMAL // 위키 문서 이름 ("/wiki/Order_(biology)")
        val t = tokens(host, path)
        return when {
            t.any { it in authWords } -> Kind.AUTH
            t.any { it in checkoutWords } -> if (t.any { it in doneWords }) Kind.ORDER_DONE else Kind.CHECKOUT
            else -> Kind.NORMAL
        }
    }

    // 같은 사이트: 마지막 두 마디, 둘째 마디가 co/or/go/ac/ne 같은 것이면 세 마디 ("checkout.gmarket.co.kr" → gmarket.co.kr)
    private val secondLevel = setOf("co", "or", "go", "ac", "ne", "re", "pe", "com", "net", "org")
    fun site(host: String): String {
        val p = host.lowercase().split('.')
        if (p.size <= 2) return host.lowercase()
        val n = if (p[p.size - 2] in secondLevel && p.last().length == 2) 3 else 2
        return p.takeLast(n).joinToString(".")
    }

    // 직전에 본 상품(일반) 페이지 제목, 사이트별. 30분 넘으면 버림
    private const val PRODUCT_MS = 30 * 60_000L
    private val recent = HashMap<String, Pair<String, Long>>()

    @Synchronized fun remember(host: String, title: String, ts: Long) { recent[site(host)] = title to ts }
    @Synchronized fun forget() = recent.clear()
    @Synchronized private fun product(host: String, ts: Long): String? =
        recent[site(host)]?.takeIf { ts - it.second in 0..PRODUCT_MS }?.first

    /** 주문·결제 페이지에 남길 제목. 화면 글자는 안 씀 */
    fun orderTitle(kind: Kind, host: String, ts: Long): String {
        val p = product(host, ts)
        val label = if (kind == Kind.ORDER_DONE) "주문 완료" else "주문 중"
        return if (p != null) "$label: $p" else label
    }

    // 화면 줄이 주소·전화번호처럼 생겼으면 제목·요약 후보에서 뺌 (주문 페이지 말고도 회원정보·예약 확인 페이지 대비)
    // "서울특별시 성동구 성수이로26길 13", "경기도 성남시 분당구 …", "○○로 12번길 3"
    private val addressRe = Regex(
        """[가-힣]+(특별시|광역시|특별자치시|특별자치도|도|시)\s+[가-힣]+(시|군|구)(\s|$)|[가-힣0-9]+(로|길)\s*\d+(-\d+)?(\s|$|\()""",
    )
    private val phoneRe = Regex("""(^|\D)01[016789][-.\s]?\d{3,4}[-.\s]?\d{4}(\D|$)""")
    fun looksPersonal(t: String) = addressRe.containsMatchIn(t) || phoneRe.containsMatchIn(t)
}
