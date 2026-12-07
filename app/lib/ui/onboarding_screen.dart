import 'package:flutter/material.dart';

import '../data/native_bridge.dart';
import '../data/supported_apps.dart';
import '../logic/embedding_service.dart';
import 'parts.dart';
import 'tokens.dart';

/// 첫 실행 안내. 질문: "이 앱이 뭘 읽고, 켜려면 뭘 해야 해?"
/// 11-02 검증: 설명 없이 알림 권한부터 뜨고, APK로 깔면 접근성 토글이 "제한된 설정"으로 막히는데 푸는 법이 없었고,
/// 앱별 토글·검색 모델을 켜야 한다는 말이 홈에 없었음.
class OnboardingScreen extends StatefulWidget {
  final EmbeddingService embed;
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.embed, required this.onDone});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> with WidgetsBindingObserver {
  bool _serviceOn = false;
  bool _notifications = false;
  Set<String> _enabled = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.embed.addListener(_rebuild);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.embed.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  // 설정 앱에서 돌아오면 다시 확인
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final on = await NativeBridge.isServiceEnabled();
    final apps = await NativeBridge.enabledApps();
    final notif = await NativeBridge.notificationsAllowed();
    if (mounted) {
      setState(() {
        _serviceOn = on;
        _enabled = apps.toSet();
        _notifications = notif;
      });
    }
  }

  Future<void> _toggle(String pkg, bool on) async {
    final next = {..._enabled};
    on ? next.add(pkg) : next.remove(pkg);
    await NativeBridge.setEnabledApps(next.toList());
    setState(() => _enabled = next);
  }

  Widget _step(int n, String title, bool done, List<Widget> children) => Panel(
        title: '$n. $title',
        trailing: done ? Icon(Icons.check_circle, color: T.text, size: 22, semanticLabel: '완료') : null,
        children: children,
      );

  Widget _text(String s) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(s, style: T.body));

  Widget _hint(String s) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(s, style: T.meta));

  @override
  Widget build(BuildContext context) {
    final e = widget.embed;
    final p = e.installProgress;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(T.pad, 24, T.pad, 32),
          children: [
            Row(children: [LoopMark(), const SizedBox(width: 10), Text('룹시 시작하기', style: T.title)]),
            const SizedBox(height: 12),
            Text('크롬·네이버·유튜브·인스타에서 본 것을 이 폰 안에서 작업으로 묶어, 하다 만 일을 다시 꺼내 주고 '
                '"어디서 봤더라"를 흐릿한 말로 찾게 해 줘요.',
                style: T.lead),
            const SizedBox(height: T.gap),
            _step(1, '무엇을 남기나요', true, [
              _text('남겨요: 5초 이상 본 화면의 제목, 짧은 요약, 작성자·채널, 크롬 페이지 주소(경로까지), 본 시각'),
              _text('안 남겨요: 본문 전체, 대화, 입력한 글자, 비밀번호, 주소의 ? 뒤(검색어·로그인 값)'),
              _hint('모두 이 폰 안에만 암호화해 저장해요. 카톡 대화·금융·인증 앱 화면은 읽은 글자를 바로 버려요. '
                  '6개월이 지난 기록은 자동으로 지워요.'),
            ]),
            const SizedBox(height: T.gap),
            _step(2, '접근성에서 "룹시 수집" 켜기', _serviceOn, [
              _text('다른 앱 화면의 제목을 읽으려면 안드로이드 접근성 권한이 필요해요. 켤 때 "기기 제어" 경고가 뜨지만, '
                  '룹시는 아래 3번에서 고른 앱의 화면만 읽어요.'),
              Row(children: [
                PrimaryButton(_serviceOn ? '켜져 있어요' : '접근성 설정 열기', onPressed: NativeBridge.openAccessibilitySettings),
              ]),
              const SizedBox(height: 12),
              _hint('토글이 회색이라 안 켜지면(스토어 밖에서 설치한 앱은 막혀 있어요): 앱 정보 → 오른쪽 위 ⋮ → '
                  '"제한된 설정 허용"을 누른 뒤 다시 켜 주세요.'),
              Row(children: [SecondaryButton('앱 정보 열기', onPressed: NativeBridge.openAppInfo)]),
            ]),
            const SizedBox(height: T.gap),
            _step(3, '모을 앱 고르기', _enabled.isNotEmpty, [
              _hint('켠 앱만 읽어요. 나중에 설정에서 바꿀 수 있어요.'),
              for (final a in supportedApps)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(a.name, style: T.body),
                  subtitle: Text(a.collects, style: T.meta),
                  value: _enabled.contains(a.pkg),
                  onChanged: (v) => _toggle(a.pkg, v),
                  // 설정 화면과 같이 켜짐은 거의 검정 (청록은 '멈춘 자리'에만)
                  activeTrackColor: T.primary,
                  activeThumbColor: T.onPrimary,
                  inactiveTrackColor: T.secondary,
                  inactiveThumbColor: T.muted,
                ),
            ]),
            const SizedBox(height: T.gap),
            _step(4, '검색 모델 받기', e.ready, [
              _text(e.ready
                  ? '준비됐어요. 뜻으로 찾기와 작업 묶기가 이 폰 안에서 돌아요.'
                  : p != null
                      ? '내려받는 중 ${(p * 100).round()}%'
                      : '뜻으로 찾고 묶는 모델이에요. 한 번만 내려받으면 이 폰 안에서만 돌아요 (와이파이 권장).'),
              if (e.error != null) _hint(e.error!),
              if (!e.ready && p == null) Row(children: [SecondaryButton('내려받기', onPressed: e.install)]),
            ]),
            const SizedBox(height: T.gap),
            _step(5, '알림 허용', _notifications, [
              _text('하루 한 번 하다 만 일을 하나 알려 주고, 수집이 멈추면 알려 줘요. 설정에서 끌 수 있어요.'),
              if (!_notifications) Row(children: [SecondaryButton('알림 허용', onPressed: NativeBridge.requestNotifications)]),
            ]),
            const SizedBox(height: 24),
            Row(children: [
              PrimaryButton(_serviceOn ? '시작하기' : '나중에 켤게요', onPressed: widget.onDone),
            ]),
          ],
        ),
      ),
    );
  }
}
