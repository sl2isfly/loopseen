import 'package:flutter/material.dart';

import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../data/supported_apps.dart';
import '../logic/embedding_service.dart';

/// 최소 설정: 서비스 상태, 앱별 수집 토글(기본 전부 꺼짐), 전체 삭제.
class SettingsScreen extends StatefulWidget {
  final CaptureRepository repo;
  final EmbeddingService embed;
  const SettingsScreen({super.key, required this.repo, required this.embed});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  bool _serviceOn = false;
  Set<String> _enabled = {};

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
    final on = await NativeBridge.isServiceEnabled();
    final apps = await NativeBridge.enabledApps();
    if (mounted) {
      setState(() {
        _serviceOn = on;
        _enabled = apps.toSet();
      });
    }
  }

  Future<void> _toggle(String pkg, bool on) async {
    final next = {..._enabled};
    on ? next.add(pkg) : next.remove(pkg);
    await NativeBridge.setEnabledApps(next.toList());
    setState(() => _enabled = next);
  }

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('전체 삭제'),
        content: const Text('수집된 기록을 모두 지울까요? 되돌릴 수 없어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('삭제')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.repo.deleteAll();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('모두 지웠어요')));
    }
  }

  // 뜻으로 찾기·묶기용 모델 (기기 안에서만 돌고, 인터넷은 처음 내려받을 때만 씀)
  Widget _modelTile() {
    final e = widget.embed;
    final p = e.installProgress;
    return ListTile(
      leading: Icon(e.ready ? Icons.memory : Icons.download,
          color: e.ready ? Colors.green : null),
      title: Text(e.ready ? '검색 모델 준비됨' : '검색 모델 없음'),
      subtitle: Text(e.error ??
          (p != null
              ? '내려받는 중 ${(p * 100).round()}%'
              : e.ready
                  ? '이번 실행에서 벡터 ${e.indexed}개 만듦'
                  : '한 번만 내려받으면 기기 안에서만 돌아가요 (와이파이 권장)')),
      trailing: e.ready || p != null
          ? null
          : TextButton(onPressed: e.install, child: const Text('내려받기')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('수집 설정')),
      body: ListView(
        children: [
          ListTile(
            leading: Icon(_serviceOn ? Icons.check_circle : Icons.error_outline,
                color: _serviceOn ? Colors.green : Colors.orange),
            title: Text(_serviceOn ? '수집 서비스 켜짐' : '수집 서비스 꺼짐'),
            subtitle: const Text('설정 > 접근성 > 설치된 앱 > 룹시 수집'),
            trailing: TextButton(
              onPressed: NativeBridge.openAccessibilitySettings,
              child: const Text('설정 열기'),
            ),
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text('수집할 앱 (켠 앱의 제목·짧은 요약만 기기 안에 저장)'),
          ),
          for (final a in supportedApps)
            SwitchListTile(
              title: Text(a.name),
              value: _enabled.contains(a.pkg),
              onChanged: (v) => _toggle(a.pkg, v),
            ),
          const Divider(),
          ListenableBuilder(listenable: widget.embed, builder: (_, _) => _modelTile()),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text('수집 기록 전체 삭제'),
            onTap: _deleteAll,
          ),
        ],
      ),
    );
  }
}
