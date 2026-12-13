import 'package:flutter/material.dart';

import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../data/todo_repository.dart';
import '../data/supported_apps.dart';
import '../logic/embedding_service.dart';
import '../logic/query_expander.dart';
import '../logic/record_filter.dart';
import '../logic/task_namer.dart';
import '../logic/todo_polisher.dart';
import '../logic/task_service.dart';
import 'format.dart';
import 'onboarding_screen.dart';
import 'parts.dart';
import 'tokens.dart';

/// 보관 기간(달). 지우는 건 Kotlin `Retention.MONTHS`가 함 → 두 값이 같아야 함
const keepMonths = 6;

/// 설정 '얼마나' 줄: 작업으로 묶는 기간([groupDays]일), 보관 기간, 지금 가장 오래된 기록이 언제 지워지는지
String keepLine(int groupDays, DateTime? oldest, DateTime now) {
  // 기록 화면은 보기마다 최근 recordShown줄만 보여서 "기록에 남는다"고만 쓰면 틀림 (검색은 전부 봄)
  final base = '최근 $groupDays일 동안 본 것만 작업으로 묶어요. 그보다 오래된 건 작업에서 빠지고 검색으로 찾을 수 있어요'
      '(기록 화면엔 최근 $recordShown개까지만 보여요). $keepMonths개월이 지나면 말해 놓은 일과 함께 자동으로 지워요.';
  if (oldest == null) return base;
  String day(DateTime d) => '${d.year == now.year ? '' : '${d.year}년 '}${d.month}월 ${d.day}일';
  final gone = DateTime(oldest.year, oldest.month + keepMonths, oldest.day);
  return '$base 지금 가장 오래된 기록은 ${day(oldest)} 것이고, ${day(gone)}쯤 지워져요.';
}

/// 기록 지우기 줄의 개수 글자. 말해 놓은 일이 0개면 뒷부분은 뺌.
String deleteCountText(int captures, int todos) =>
    todos == 0 ? '기록 $captures개' : '기록 $captures개 · 말해 놓은 일 $todos개';

/// 쓴 횟수 한 줄 ("검색 3번(결과 연 것 2) · 열기 4 · …"). 하나도 없으면 null
String? useSummary(Map<String, int> c) {
  int n(String k) => c[k] ?? 0;
  if (c.values.every((v) => v == 0)) return null;
  return [
    '검색 ${n(Use.search)}번(결과 연 것 ${n(Use.searchOpen)})',
    '열기 ${n(Use.open)}',
    '추천 열기 ${n(Use.recOpen)}',
    '나중에 ${n(Use.snooze)}',
    '치우기 ${n(Use.dismiss)}',
    '할 일 했음 ${n(Use.todoDone)}',
  ].join(' · ');
}

/// 수집 설정. 토글마다 그 설정이 만든 것(최근 14일 기록 수·마지막 시각)을 옆에 보여줌 (taste-skill §8.2).
/// 지우기는 맨 끝 따로, 몇 개를 지우는지 말하고 확인받음.
class SettingsScreen extends StatefulWidget {
  final CaptureRepository repo;
  final EmbeddingService embed;
  final TaskService tasks;
  const SettingsScreen({super.key, required this.repo, required this.embed, required this.tasks});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  static const _window = Duration(days: 14);
  bool _serviceOn = false;
  bool _sensitiveTimes = true;
  bool _remind = true;
  bool _naming = false;
  bool _expandOn = false;
  bool _recOn = true; // 추천 (예전에 찾아본 관련 기록)
  bool _measured = true; // 하다 만 일을 실제로 본 시간으로 고름
  bool _todoOn = false;
  bool _igTodoOn = false;
  bool _todoWhoOn = false;
  bool _polishOn = false;
  bool _judgeOn = false;
  Set<String> _enabled = {};
  Map<String, (int, DateTime)> _stats = {};
  int _hour = 0, _today = 0, _all = 0, _timeOnly = 0;
  int _hourTodo = 0, _todayTodo = 0, _allTodo = 0;
  DateTime? _oldest; // 가장 오래된 기록 시각 (언제 자동으로 지워지는지 보여 주려고)
  Map<String, int> _use7 = {}, _useAll = {};
  DateTime? _useStart;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // 접근성 설정에서 돌아왔을 때 상태 다시 확인
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final on = await NativeBridge.isServiceEnabled();
    final apps = await NativeBridge.enabledApps();
    final st = await NativeBridge.sensitiveTimes();
    final remind = await NativeBridge.remindDaily();
    final stats = await widget.repo.appStats(since: now.subtract(_window));
    final hour = await widget.repo.countSince(now.subtract(const Duration(hours: 1)));
    final today = await widget.repo.countSince(dayOf(now));
    final all = await widget.repo.countSince(DateTime.fromMillisecondsSinceEpoch(0));
    final hourTodo = await widget.repo.todoCountSince(now.subtract(const Duration(hours: 1)));
    final todayTodo = await widget.repo.todoCountSince(dayOf(now));
    final allTodo = await widget.repo.todoCountSince(DateTime.fromMillisecondsSinceEpoch(0));
    final timeOnly = await widget.repo.timeOnlyCount(now.subtract(_window));
    final naming = await widget.tasks.namer.enabled();
    final todoOn = await NativeBridge.kakaoTodo();
    final igTodoOn = await NativeBridge.igTodo();
    final todoWhoOn = await NativeBridge.todoWho();
    final polishOn = await _polisher().enabled();
    final judgeOn = await NativeBridge.todoLlm();
    final expandOn = await QueryExpander(widget.repo).enabled();
    final use7 = await widget.repo.useCounts(now.subtract(const Duration(days: 7)));
    final useAll = await widget.repo.useCounts(DateTime.fromMillisecondsSinceEpoch(0));
    final useStart = await widget.repo.useStart();
    final oldest = await widget.repo.oldest();
    final recOn = await widget.tasks.prefOn(TaskService.prefRecommend);
    final measured = await widget.tasks.prefOn(TaskService.prefMeasured);
    if (mounted) {
      setState(() {
        _recOn = recOn;
        _measured = measured;
        _oldest = oldest;
        _use7 = use7;
        _useAll = useAll;
        _useStart = useStart;
        _serviceOn = on;
        _enabled = apps.toSet();
        _sensitiveTimes = st;
        _remind = remind;
        _stats = stats;
        _hour = hour;
        _today = today;
        _all = all;
        _hourTodo = hourTodo;
        _todayTodo = todayTodo;
        _allTodo = allTodo;
        _timeOnly = timeOnly;
        _naming = naming;
        _expandOn = expandOn;
        _todoOn = todoOn;
        _igTodoOn = igTodoOn;
        _todoWhoOn = todoWhoOn;
        _polishOn = polishOn;
        _judgeOn = judgeOn;
      });
    }
  }

  TodoPolisher _polisher() => TodoPolisher(TodoRepository(widget.repo.database), RelayPolishSource(), widget.repo);

  Future<void> _toggle(String pkg, bool on) async {
    final next = {..._enabled};
    on ? next.add(pkg) : next.remove(pkg);
    await NativeBridge.setEnabledApps(next.toList());
    setState(() => _enabled = next);
  }

  Future<void> _delete(String what, int count, int todos, Future<void> Function() run) async {
    if (count + todos == 0) return;
    final total = count + todos;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$what 지울까요?'),
        content: Text(todos == 0
            ? '수집 기록 $count개와 그 검색용 정보를 이 폰에서 지워요. 되돌릴 수 없어요.'
            : '수집 기록 $count개, 말해 놓은 일 $todos개와 그 검색용 정보를 이 폰에서 지워요. 되돌릴 수 없어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: T.negative),
            child: Text('$total개 지우기'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await run();
    widget.tasks.invalidate();
    await _load();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$total개 지웠어요')));
  }

  String _statLine(String pkg, bool on, DateTime now) {
    final s = _stats[pkg];
    if (s == null) return on ? '14일 동안 기록 없음' : '꺼져 있음';
    return '14일 ${s.$1}개 · ${when(s.$2, now)}';
  }

  Widget _switch(bool v, ValueChanged<bool> onChanged) => Switch(
        value: v,
        onChanged: onChanged,
        // 켜짐은 브랜드 색이 아니라 거의 검정 (app-screens §8.1)
        activeTrackColor: T.primary,
        activeThumbColor: T.onPrimary,
        inactiveTrackColor: T.secondary,
        inactiveThumbColor: T.muted,
        trackOutlineColor: WidgetStatePropertyAll(T.border),
      );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: const Text('수집 설정')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(T.pad, 4, T.pad, 32),
        children: [
          Panel(
            title: '수집 서비스',
            children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_serviceOn ? '켜져 있어요' : '꺼져 있어요', style: T.body),
                    const SizedBox(height: 2),
                    Text(
                      _serviceOn ? '오늘 $_today개 기록' : '지금은 아무것도 기록되지 않아요',
                      style: T.meta.copyWith(color: _serviceOn ? T.muted : T.negative, fontFeatures: T.tabular),
                    ),
                  ]),
                ),
                SecondaryButton('접근성 설정', onPressed: NativeBridge.openAccessibilitySettings),
              ]),
              const SizedBox(height: 8),
              Text('설정 › 접근성 › 설치된 앱 › 룹시 수집', style: T.meta),
            ],
          ),
          const SizedBox(height: T.gap),
          Panel(
            title: '수집할 앱',
            children: [
              for (final a in supportedApps) ...[
                RowCard(
                  padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(a.name, style: T.body),
                        const SizedBox(height: 3),
                        Text(a.collects, style: T.meta),
                        const SizedBox(height: 6),
                        Text(_statLine(a.pkg, _enabled.contains(a.pkg), now),
                            style: T.meta.copyWith(color: T.text, fontFeatures: T.tabular)),
                      ]),
                    ),
                    _switch(_enabled.contains(a.pkg), (v) => _toggle(a.pkg, v)),
                  ]),
                ),
                if (a != supportedApps.last) const SizedBox(height: 8),
              ],
            ],
          ),
          const SizedBox(height: T.gap),
          Panel(
            title: '민감 앱',
            children: [
              RowCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('쓴 시각만 남기기', style: T.body),
                      const SizedBox(height: 3),
                      Text(
                        '카톡 대화, 은행·토스·카카오뱅크, 인증 앱은 화면 글자를 읽지 않아요. 켜 두면 "언제 썼는지"만 남겨서 '
                        '하던 일이 어디서 끊겼는지 알 수 있어요. 끄면 이 앱들은 아예 기록하지 않아요. '
                        '(아래 "말해 놓은 일"을 켜면 카톡 대화 화면만 기기 안에서 읽어요.)',
                        style: T.meta,
                      ),
                      const SizedBox(height: 6),
                      Text(_timeOnly == 0 ? '14일 동안 기록 없음' : '14일 동안 $_timeOnly번',
                          style: T.meta.copyWith(color: T.text, fontFeatures: T.tabular)),
                    ]),
                  ),
                  _switch(_sensitiveTimes, (v) async {
                    await NativeBridge.setSensitiveTimes(v);
                    setState(() => _sensitiveTimes = v);
                  }),
                ]),
              ),
            ],
          ),
          const SizedBox(height: T.gap),
          Panel(
            title: '남기는 것과 안 남기는 것',
            children: [
              _keyValue('남겨요', '5초 이상 본 화면의 제목, 짧은 요약(첫 문단·캡션 첫 줄), 작성자·채널, 크롬 페이지 주소(사이트와 경로까지), 본 시각, 앱'),
              const SizedBox(height: 10),
              _keyValue('안 남겨요', '본문 전체, 대화, 입력한 글자, 주소의 ? 뒤(검색어·로그인·추적 값), 검색 결과 화면, 비밀번호'),
              const SizedBox(height: 10),
              _keyValue('어디에', '이 폰 안에만, 암호화해서. 백업에도 안 들어가요. 인터넷은 검색 모델을 처음 받을 때와, 아래 AI 기능을 켰을 때만 써요'),
              const SizedBox(height: 10),
              _keyValue('얼마나', keepLine(TaskService.window.inDays, _oldest, DateTime.now())),
            ],
          ),
          const SizedBox(height: T.gap),
          Panel(
            title: '알림',
            children: [
              RowCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('하다 만 일 하루 한 번', style: T.body),
                      const SizedBox(height: 3),
                      Text('저녁 8시쯤, 어제·오늘 여러 번 들여다본 문서나 보다 만 영상 하나를 알려 줘요. '
                          '같은 건 일주일에 한 번만, 치우거나 나중에로 미룬 것·작업에서 뺀 건 빼요. 이 폰 안에서만 골라요.',
                          style: T.meta),
                    ]),
                  ),
                  _switch(_remind, (v) async {
                    await NativeBridge.setRemindDaily(v);
                    setState(() => _remind = v);
                  }),
                ]),
              ),
            ],
          ),
          const SizedBox(height: T.gap),
          Panel(
            title: '이어보기',
            children: [
              RowCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('예전에 본 관련 기록 추천', style: T.body),
                      const SizedBox(height: 3),
                      Text(
                          '홈에서 이어볼 일과 뜻이 가까운, ${TaskService.window.inDays}일보다 전에 찾아본 내 기록을 ${TaskService.recShown}개까지 보여 줘요. '
                          '밖에서 가져오는 게 아니라 이 폰에 쌓인 기록 안에서만, 이 폰 안에서 골라요(서버 안 씀).',
                          style: T.meta),
                    ]),
                  ),
                  _switch(_recOn, (v) async {
                    await widget.tasks.setPrefOn(TaskService.prefRecommend, v);
                    if (mounted) setState(() => _recOn = v);
                  }),
                ]),
              ),
              const SizedBox(height: 8),
              RowCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('실제로 본 시간으로 고르기', style: T.body),
                      const SizedBox(height: 3),
                      Text(
                          '켜면 화면을 실제로 본 시간을 재서, 오래 봤거나 다시 온 것만 하다 만 일로 올려요. '
                          '끄면 예전처럼 다음 기록까지의 간격으로 어림해요(잠깐 스친 것도 뜰 수 있어요).',
                          style: T.meta),
                    ]),
                  ),
                  _switch(_measured, (v) async {
                    await widget.tasks.setPrefOn(TaskService.prefMeasured, v);
                    if (mounted) setState(() => _measured = v);
                  }),
                ]),
              ),
            ],
          ),
          const SizedBox(height: T.gap),
          Panel(
            title: '말해 놓은 일',
            children: [
              RowCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('카톡에서 말해 놓은 일 모으기', style: T.body),
                      const SizedBox(height: 3),
                      Text(
                        '카톡 대화 화면을 기기 안에서 읽고, 내가 \'해야 되는데\'·\'이따 할게\'처럼 말한 일만 짧은 문구(20자)와 시각으로 남겨요. '
                        "상대가 '~ 제출 부탁드립니다'처럼 부탁한 일도 '과제 제출해야 함' 같은 짧은 문구로만 남겨요. "
                        '대화 원문은 남기지 않고, 방·사람 이름도 아래에서 따로 켜지 않으면 안 남겨요.',
                        style: T.meta,
                      ),
                    ]),
                  ),
                  _switch(_todoOn, (v) async {
                    await NativeBridge.setKakaoTodo(v);
                    setState(() => _todoOn = v);
                  }),
                ]),
              ),
              const SizedBox(height: 8),
              RowCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('인스타 DM에서 말해 놓은 일 모으기', style: T.body),
                      const SizedBox(height: 3),
                      Text(
                        '인스타 DM 대화 화면을 기기 안에서 읽고, 내가 말한 할 일만 짧은 문구(20자)와 시각으로 남겨요. '
                        '상대가 부탁한 일도 짧은 문구로만 남겨요. DM 원문은 남기지 않고, 상대 이름도 아래에서 따로 켜지 않으면 안 남겨요. 인스타 수집 토글과 따로예요.',
                        style: T.meta,
                      ),
                    ]),
                  ),
                  _switch(_igTodoOn, (v) async {
                    await NativeBridge.setIgTodo(v);
                    setState(() => _igTodoOn = v);
                  }),
                ]),
              ),
              if (_todoOn || _igTodoOn) ...[
                const SizedBox(height: 8),
                RowCard(
                  padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('누구와의 대화인지도 남기기', style: T.body),
                        const SizedBox(height: 3),
                        Text(
                          '할 일이 잡힐 때 그 대화방·상대 이름(30자까지)을 할 일 옆에 같이 적어요. 이 폰 안에만 남고 서버로는 안 보내요. '
                          '꺼 두면 이름은 읽지도 않아요.',
                          style: T.meta,
                        ),
                      ]),
                    ),
                    _switch(_todoWhoOn, (v) async {
                      await NativeBridge.setTodoWho(v);
                      setState(() => _todoWhoOn = v);
                    }),
                  ]),
                ),
                const SizedBox(height: 8),
                RowCard(
                  padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('AI로 문구 다듬기', style: T.body),
                        const SizedBox(height: 3),
                        Text(
                          '남긴 문구 하나씩(최대 40자)을 서버(Claude)에 보내 더 읽기 좋게 고쳐요. 시각·상대·방 이름은 안 보내요. 끄면 아무것도 안 보내요.',
                          style: T.meta,
                        ),
                        if (!namerConfigured) ...[
                          const SizedBox(height: 6),
                          Text('이 빌드엔 서버 연결이 없어서 쓸 수 없어요', style: T.meta.copyWith(color: T.text)),
                        ],
                      ]),
                    ),
                    _switch(_polishOn, (v) async {
                      if (!namerConfigured) return;
                      await _polisher().setEnabled(v);
                      setState(() => _polishOn = v);
                    }),
                  ]),
                ),
                const SizedBox(height: 8),
                RowCard(
                  padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('AI로 할 일 판정', style: T.body),
                        const SizedBox(height: 3),
                        Text(
                          '규칙이 할 일 같다고 본 내 말풍선과 그 앞뒤 내 말 몇 개(짧은 대답 앞이면 상대 말 하나)를 서버(Claude)에 보내 '
                          '진짜 할 일인지 한 번 더 봐요. 전화번호·계좌·메일은 가려서 보내고, 방·사람 이름과 시각은 안 보내요. '
                          '서버는 받은 말을 저장하지 않아요. 실패하면 기기 안 규칙 결과를 써요.',
                          style: T.meta,
                        ),
                        if (relayUrl.isEmpty) ...[
                          const SizedBox(height: 6),
                          Text('이 빌드엔 중계 서버 연결이 없어서 쓸 수 없어요', style: T.meta.copyWith(color: T.text)),
                        ],
                      ]),
                    ),
                    _switch(_judgeOn, (v) async {
                      if (relayUrl.isEmpty) return;
                      await NativeBridge.setTodoLlm(v, relayUrl, relayToken);
                      setState(() => _judgeOn = v);
                    }),
                  ]),
                ),
              ],
            ],
          ),
          const SizedBox(height: T.gap),
          Panel(
            title: '작업 이름',
            children: [
              RowCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('AI로 작업 이름 짓기', style: T.body),
                      const SizedBox(height: 3),
                      Text(
                        '묶인 작업마다 제목 5개까지를 서버(Claude)에 보내 짧은 이름을 받아요. 작성자·사이트·시각·요약은 안 보내요. '
                        '받은 이름은 이 폰에 저장해서 같은 작업은 다시 안 보내요. 지어진 이름들만 한 번 더 보내 같은 주제(예: 컴퓨터 부품)끼리 '
                        '합쳐요. 끄면 묶음 안 대표 제목을 쓰고 합치지도 않아요.',
                        style: T.meta,
                      ),
                      if (!namerConfigured) ...[
                        const SizedBox(height: 6),
                        Text('이 빌드엔 서버 연결이 없어서 쓸 수 없어요',
                            style: T.meta.copyWith(color: T.text)),
                      ],
                    ]),
                  ),
                  _switch(_naming, (v) async {
                    if (!namerConfigured) return;
                    await widget.tasks.namer.setEnabled(v);
                    setState(() => _naming = v);
                  }),
                ]),
              ),
            ],
          ),
          const SizedBox(height: T.gap),
          Panel(
            title: '기억 검색',
            children: [
              RowCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('AI로 검색어 넓히기', style: T.body),
                      const SizedBox(height: 3),
                      Text(
                        '검색할 때 검색어(60자까지)만 서버(Claude)에 보내 다른 표기·관련 이름을 받아 같이 찾아요. '
                        '예: 엔트로픽 → 앤트로픽, Claude. 기록은 안 보내요.',
                        style: T.meta,
                      ),
                      if (relayUrl.isEmpty) ...[
                        const SizedBox(height: 6),
                        Text('이 빌드엔 서버 연결이 없어서 쓸 수 없어요', style: T.meta.copyWith(color: T.text)),
                      ],
                    ]),
                  ),
                  _switch(_expandOn, (v) async {
                    if (relayUrl.isEmpty) return;
                    await QueryExpander(widget.repo).setEnabled(v);
                    if (mounted) setState(() => _expandOn = v);
                  }),
                ]),
              ),
            ],
          ),
          const SizedBox(height: T.gap),
          // 실제로 얼마나 쓰는지 (발표·점수 조정용). 종류와 시각만 세고 검색어·제목은 안 남김
          Panel(
            title: '룹시를 쓴 횟수',
            children: [
              _keyValue('최근 7일', useSummary(_use7) ?? '아직 없음'),
              const SizedBox(height: 10),
              _keyValue('전체', useSummary(_useAll) ?? '아직 없음'),
              const SizedBox(height: 10),
              Text(
                  '횟수와 시각만 이 폰 안에 남겨요. 검색어·제목은 안 남기고, 수집 기록을 지워도 이 숫자는 남아요.'
                  '${_useStart == null ? '' : ' ${_useStart!.month}월 ${_useStart!.day}일부터 셌어요.'}',
                  style: T.meta),
            ],
          ),
          const SizedBox(height: T.gap),
          ListenableBuilder(listenable: widget.embed, builder: (_, _) => _model()),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (ctx) => OnboardingScreen(embed: widget.embed, onDone: () => Navigator.of(ctx).pop()))),
              style: TextButton.styleFrom(foregroundColor: T.text, minimumSize: const Size(0, 44)),
              child: const Text('처음 안내 다시 보기'),
            ),
          ),
          const SizedBox(height: 28),
          // 지우기는 맨 끝, 따로 (app-screens §8.2 destructive actions)
          Text('기록 지우기', style: T.section),
          const SizedBox(height: 4),
          Text('지운 기록은 되돌릴 수 없어요. 수집 설정은 그대로예요.', style: T.meta),
          const SizedBox(height: 8),
          _deleteRow('최근 1시간', _hour, _hourTodo, () => widget.repo.deleteSince(now.subtract(const Duration(hours: 1)))),
          _deleteRow('오늘 기록', _today, _todayTodo, () => widget.repo.deleteSince(dayOf(now))),
          _deleteRow('전체 기록', _all, _allTodo, widget.repo.deleteAll),
        ],
      ),
    );
  }

  Widget _keyValue(String k, String v) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 64, child: Text(k, style: T.meta.copyWith(color: T.text, fontWeight: FontWeight.w600))),
        Expanded(child: Text(v, style: T.meta)),
      ]);

  Widget _deleteRow(String what, int count, int todos, Future<void> Function() run) => SizedBox(
        height: 48,
        child: Row(children: [
          Expanded(child: Text(what, style: T.body)),
          Flexible(
            flex: 2,
            child: Text(deleteCountText(count, todos),
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: T.meta.copyWith(fontFeatures: T.tabular)),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: count + todos == 0 ? null : () => _delete(what, count, todos, () async => run()),
            style: TextButton.styleFrom(foregroundColor: T.negative, minimumSize: const Size(56, 44)),
            child: const Text('지우기'),
          ),
        ]),
      );

  // 뜻으로 찾기·묶기용 모델 (기기 안에서만 돌고, 인터넷은 처음 내려받을 때만 씀)
  Widget _model() {
    final e = widget.embed;
    final p = e.installProgress;
    return Panel(
      title: '검색 모델',
      children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.ready ? '준비됨' : '없음', style: T.body),
              const SizedBox(height: 2),
              Text(
                e.error ??
                    (p != null
                        ? '내려받는 중 ${(p * 100).round()}%'
                        : e.ready
                            ? 'EmbeddingGemma, 이 폰 안에서만 돌아요'
                            : '한 번만 내려받으면 이 폰 안에서만 돌아요 (와이파이 권장)'),
                style: T.meta,
              ),
            ]),
          ),
          if (!e.ready && p == null) SecondaryButton('내려받기', onPressed: e.install),
        ]),
      ],
    );
  }
}
