package com.loopseen.app

import android.app.SearchManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri

// 이어보기 "열기": 크롬은 저장해 둔 주소(경로까지)로 그 페이지에 바로 간다.
// 나머지 앱은 주소가 안 읽혀서, 제목·작성자·도메인으로 갈 수 있는 가장 가까운 곳을 연다.
object SourceOpener {
    private const val YOUTUBE = "com.google.android.youtube"
    private const val INSTAGRAM = "com.instagram.android"
    private const val CHROME = "com.android.chrome"
    private const val NAVER = "com.nhn.android.search"

    fun open(ctx: Context, pkg: String, title: String, author: String?, domain: String?, url: String? = null): Boolean {
        val q = Uri.encode(title)
        // 유튜브는 제목만으로 찾으면 같은 제목의 다른 영상이 먼저 뜰 때가 있어서 "@채널 제목"으로 (11-30)
        val ytQuery = listOfNotNull(author?.takeIf { it.startsWith("@") }, title).joinToString(" ")
        val intents = if (url != null) listOf(view("https://$url", CHROME)) + listOfNotNull(webIntent(title, domain)) else when (pkg) {
            YOUTUBE -> listOf(
                Intent(Intent.ACTION_SEARCH).setPackage(YOUTUBE).putExtra(SearchManager.QUERY, ytQuery),
                view("https://www.youtube.com/results?search_query=${Uri.encode(ytQuery)}", YOUTUBE),
            )
            INSTAGRAM -> listOfNotNull(author?.let { view("https://www.instagram.com/${Uri.encode(it)}/", INSTAGRAM) })
            NAVER -> listOf(view("https://m.search.naver.com/search.naver?query=$q", NAVER))
            else -> listOfNotNull(webIntent(title, domain))
        } + listOfNotNull(ctx.packageManager.getLaunchIntentForPackage(pkg))
        for (i in intents) {
            try {
                ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: ActivityNotFoundException) {
            } catch (_: SecurityException) {
            }
        }
        return false
    }

    // 위키는 문서 이름이 곧 주소라 바로, 나머지는 그 사이트 안에서 제목 검색 (크롬, 카톡 링크 둘 다 크롬으로)
    private fun webIntent(title: String, domain: String?): Intent? {
        domain ?: return null
        val url = when {
            domain == "namu.wiki" -> "https://namu.wiki/w/${Uri.encode(title)}"
            domain.endsWith("wikipedia.org") -> "https://$domain/wiki/${Uri.encode(title.replace(' ', '_'))}"
            else -> "https://www.google.com/search?q=${Uri.encode("site:$domain $title")}"
        }
        return view(url, CHROME)
    }

    private fun view(url: String, pkg: String?) = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply { pkg?.let(::setPackage) }
}
