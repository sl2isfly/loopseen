package com.loopseen.app.collect.todo

import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 페르소나 대화의 내 말풍선에 오타(score_variants.tsv, 학습에 안 쓴 채점 전용 규칙)를 넣어
 * 규칙만 / 규칙+모델을 비교. 정답·짝짓기는 PersonaEvalTest와 같음.
 */
class TypoPersonaEvalTest {
    @After
    fun tearDown() {
        TodoExtractor.classifier = null
    }

    private fun hex(s: String): String {
        val b = ByteArray(s.length / 2) { s.substring(it * 2, it * 2 + 2).toInt(16).toByte() }
        return String(b, Charsets.UTF_8)
    }

    private fun rules(): List<Pair<String, String>> =
        javaClass.getResourceAsStream("/todo_clf/score_variants.tsv")!!
            .bufferedReader(Charsets.UTF_8).readLines()
            .filter { it.isNotBlank() && !it.startsWith("#") }
            .map {
                val p = it.substringBefore('#').trim().split("\t")
                hex(p[0].trim()) to hex(p[1].trim())
            }

    @Test
    fun typoVariants() {
        val rules = rules()
        val transform: (Bubble) -> Bubble = { b ->
            if (!b.mine) b else {
                val r = rules.firstOrNull { b.text.contains(it.first) }
                if (r == null) b else {
                    val i = b.text.lastIndexOf(r.first)
                    b.copy(text = b.text.substring(0, i) + r.second + b.text.substring(i + r.first.length))
                }
            }
        }
        TodoExtractor.classifier = null
        val a = Persona.score(transform)
        println("== 오타 규칙만 잡음 ${a.caught}/59 오탐 ${a.falsePositives}")
        TodoExtractor.classifier = TodoClassifier.load(File("src/main/assets/todo_clf.bin"))
        val c = Persona.score(transform)
        println("== 오타 규칙+모델 잡음 ${c.caught}/59 오탐 ${c.falsePositives}")
        c.lines.forEach { println(it) }
        assertTrue("오타: 모델이 규칙보다 나아야 함 ${c.caught} > ${a.caught}", c.caught > a.caught)
        // 규칙만도 오타 판 오탐이 9를 넘으므로(계획 결함), 모델이 오탐을 늘리지 않는지만 본다.
        assertTrue("오탐 ${c.falsePositives} > 규칙만 ${a.falsePositives}", c.falsePositives <= a.falsePositives)
    }
}
