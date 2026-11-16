package com.loopseen.app.collect.todo

import org.junit.After
import org.junit.Test
import java.io.File

/**
 * 튜닝에 안 쓴 새 대화 40개(resources/kakao_todo/heldout.md)로 한 번만 재는 보고용 평가. 아무것도 단정하지 않음.
 * 정답 라벨은 Claude가 달았음(사용자 확인 전). @todo 키워드가 든 문구를 잡으면 맞음, 그 밖의 hit은 오탐.
 */
class HeldOutEvalTest {
    @After
    fun tearDown() {
        TodoExtractor.classifier = null
    }

    private class Dlg(val n: Int, val kws: List<String>, val bubbles: List<Bubble>)

    private fun load(): List<Dlg> {
        val text = HeldOutEvalTest::class.java.getResourceAsStream("/kakao_todo/heldout.md")!!
            .bufferedReader(Charsets.UTF_8).readText()
        val out = ArrayList<Dlg>()
        var n = 0
        var kws = ArrayList<String>()
        var bs = ArrayList<Bubble>()
        fun flush() { if (n > 0) out.add(Dlg(n, kws, bs)) }
        for (line in text.lines()) {
            val h = Regex("^## 대화 (\\d+)").find(line)
            when {
                h != null -> { flush(); n = h.groupValues[1].toInt(); kws = ArrayList(); bs = ArrayList() }
                line.startsWith("@todo ") -> kws.add(line.substring(6).trim())
                line.startsWith("[A] ") -> bs.add(Bubble(true, line.substring(4)))
                line.startsWith("[B] ") -> bs.add(Bubble(false, line.substring(4)))
            }
        }
        flush()
        return out
    }

    private fun run(label: String): Triple<Set<Int>, Int, List<String>> {
        val caught = HashSet<Int>()
        val fps = ArrayList<String>()
        val detail = ArrayList<String>()
        var total = 0
        for (d in load()) {
            total += d.kws.size
            for (hit in TodoExtractor.scan(d.bubbles).hits) {
                val kw = d.kws.firstOrNull { hit.phrase.contains(it) }
                if (kw != null) caught.add(d.n) else fps.add("d${d.n}: \"${hit.phrase}\" <- ${d.bubbles[hit.at].text}")
                detail.add("d${d.n} ${if (kw != null) "OK" else "FP"} \"${hit.phrase}\"")
            }
        }
        println("== [$label] 잡음 ${caught.size}/$total 오탐 ${fps.size}")
        println("== [$label] 잡은 대화: ${caught.sorted()}")
        fps.forEach { println("  FP $it") }
        detail.forEach { println("  hit $it") }
        return Triple(caught, fps.size, detail)
    }

    @Test
    fun report() {
        TodoExtractor.classifier = null
        val a = run("규칙만")
        TodoExtractor.classifier = TodoClassifier.load(File("src/main/assets/todo_clf.bin"))
        val b = run("규칙+모델")
        println("== 모델이 더한 맞는 대화: ${(b.first - a.first).sorted()}")
        println("== 모델이 놓친 대화(규칙만엔 있음): ${(a.first - b.first).sorted()}")
        println("== 오탐 ${a.second} -> ${b.second}")
    }
}
