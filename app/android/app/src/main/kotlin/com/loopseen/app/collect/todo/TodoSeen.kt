package com.loopseen.app.collect.todo

// 이미 본 말풍선을 기억해 새로 생긴 것만 알려준다. 해시만 메모리에 보관, 글자는 안 남김.
class TodoSeen {
    private val seen = HashSet<Int>()
    private var started = false
    /** 기준선을 잡은 뒤(방 안에 있음) */
    val active: Boolean get() = started
    /** 마지막 fresh 호출에서 앞 화면과 겹치는 말풍선이 하나도 없었나(다른 방으로 바로 넘어갔을 수 있음). */
    var disjoint = false; private set

    private fun keys(bubbles: List<Bubble>): List<Int> =
        bubbles.mapIndexed { i, b -> 31 * (if (i > 0) bubbles[i - 1].text.hashCode() else 0) + b.text.hashCode() }

    /** 새로 볼 말풍선 인덱스. 처음(또는 reset 뒤)엔 전부 본 것으로 치고 빈 집합. */
    fun fresh(bubbles: List<Bubble>): Set<Int> {
        val ks = keys(bubbles)
        disjoint = false
        if (!started) {
            started = true
            seen.addAll(ks)
            return emptySet()
        }
        val lastSeen = ks.indexOfLast { it in seen }
        disjoint = lastSeen < 0
        val out = if (lastSeen < 0) emptySet()
        else (lastSeen + 1 until ks.size).filter { ks[it] !in seen }.toSet()
        seen.addAll(ks)
        return out
    }

    fun reset() {
        seen.clear()
        started = false
        disjoint = false
    }
}
