package com.example.probe

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

class MainActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val pad = (24 * resources.displayMetrics.density).toInt()
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad, pad, pad)
        }
        layout.addView(TextView(this).apply {
            text = "접근성 프로브\n\n1) 아래 버튼으로 접근성 설정을 열고 'A11y Probe'를 켠다.\n" +
                "2) 안 켜지면 앱 정보 ⋮ → '제한된 설정 허용' 후 다시 시도.\n" +
                "3) PC에서 adb logcat -s A11yProbe 로 로그 확인."
            textSize = 16f
        })
        layout.addView(Button(this).apply {
            text = "접근성 설정 열기"
            setOnClickListener { startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)) }
        })
        layout.addView(Button(this).apply {
            text = "앱 정보 열기 (제한된 설정 허용용)"
            setOnClickListener {
                startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                        .setData(android.net.Uri.parse("package:$packageName"))
                )
            }
        })
        layout.addView(android.widget.Switch(this).apply {
            text = "확장 모드 (중요하지 않은 뷰 + 모든 창)"
            isChecked = ProbeAccessibilityService.extraFlags
            setOnCheckedChangeListener { _, on ->
                ProbeAccessibilityService.extraFlags = on
                ProbeAccessibilityService.instance?.applyFlags(on)
            }
        })
        layout.addView(TextView(this).apply {
            text = "\n추가 대상 패키지 (쉼표로 구분). 로그의 PKG-ONLY 줄에서 패키지 이름을 확인해 넣으면 내용까지 읽는다."
            textSize = 14f
        })
        val input = android.widget.EditText(this).apply {
            hint = "예: com.example.app,com.other.app"
            setText(ProbeAccessibilityService.userTargets.joinToString(","))
        }
        layout.addView(input)
        layout.addView(Button(this).apply {
            text = "대상 적용"
            setOnClickListener {
                ProbeAccessibilityService.userTargets = input.text.toString()
                    .split(",").map { it.trim() }.filter { it.isNotEmpty() }.toSet()
            }
        })
        setContentView(layout)
    }
}
