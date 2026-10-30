package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Node

// S25에서 받은 실제 덤프(LoopseenDump 로그)를 Node 리스트로 되살린다.
// 덤프에는 앱 리소스 ID가 접두어 없이 찍혀 있어서, 안드로이드 리소스 이름 모양이면 "$pkg:id/"를 다시 붙인다.
// hide: 이 ID를 가진 노드의 하위 트리를 화면에 안 보이는 것으로 표시 (예전 덤프엔 visible 정보가 없음)
object Dumps {
    private val lineRe = Regex("""^(\s*)(~?)\[(\S*)] id=(\S+) text=(.*?) desc=(.*)$""")
    private val resIdRe = Regex("""^[a-z][a-z0-9_]*$""")

    fun load(name: String, pkg: String, hide: Set<String> = emptySet()): List<Node> {
        val text = javaClass.classLoader!!.getResource("dumps/$name.txt")!!.readText(Charsets.UTF_8)
        val nodes = mutableListOf<Node>()
        var hiddenDepth = -1
        for (line in text.lines()) {
            val m = lineRe.find(line) ?: continue
            val (indent, invisible, cls, id, t, d) = m.destructured
            val depth = indent.length / 2
            if (hiddenDepth >= 0 && depth <= hiddenDepth) hiddenDepth = -1
            val rawId = id.takeIf { it != "null" }
            if (rawId in hide) hiddenDepth = depth
            nodes += Node(
                text = t.takeIf { it != "null" },
                desc = d.takeIf { it != "null" },
                id = rawId?.let { if (resIdRe.matches(it)) "$pkg:id/$it" else it },
                cls = "android.widget.$cls",
                depth = depth,
                visible = invisible.isEmpty() && hiddenDepth < 0,
            )
        }
        return nodes
    }
}
