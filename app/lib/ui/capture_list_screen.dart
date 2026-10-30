import 'dart:async';

import 'package:flutter/material.dart';

import '../data/capture.dart';
import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../data/supported_apps.dart';
import '../logic/embedding_service.dart';
import '../logic/task_service.dart';
import 'search_screen.dart';
import 'task_screen.dart';
import 'settings_screen.dart';

/// 임시 목록 화면: 수집된 행을 최근순으로. (4주차에 이어보기 홈으로 교체)
class CaptureListScreen extends StatefulWidget {
  final CaptureRepository repo;
  final EmbeddingService embed;
  final TaskService tasks;
  const CaptureListScreen({super.key, required this.repo, required this.embed, required this.tasks});

  @override
  State<CaptureListScreen> createState() => _CaptureListScreenState();
}

class _CaptureListScreenState extends State<CaptureListScreen> with WidgetsBindingObserver {
  List<Capture> _items = [];
  bool _serviceOn = true;
  StreamSubscription<int>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = NativeBridge.inserts().listen((_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) _reload();
    });
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  // 앱을 닫은 동안 쌓인 행도 다시 열 때 보이게
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  Future<void> _reload() async {
    final items = await widget.repo.recent();
    final on = await NativeBridge.isServiceEnabled();
    if (mounted) {
      setState(() {
        _items = items;
        _serviceOn = on;
      });
    }
    widget.embed.index(); // 새로 들어온 제목에 벡터 채우기 (이미 도는 중이면 무시)
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('룹시 · ${_items.length}건'),
        actions: [
          IconButton(
            icon: const Icon(Icons.workspaces_outline),
            tooltip: '작업',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => TaskScreen(tasks: widget.tasks),
            )),
          ),
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => SearchScreen(repo: widget.repo, embed: widget.embed, tasks: widget.tasks),
            )),
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => SettingsScreen(repo: widget.repo, embed: widget.embed, tasks: widget.tasks),
              ));
              _reload();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (!_serviceOn) _offBanner(),
          Expanded(child: _list()),
        ],
      ),
    );
  }

  // 재부팅·절전으로 수집 서비스가 꺼지면 아무것도 안 모임 (10-29에 이틀 동안 모르고 지나감)
  Widget _offBanner() {
    return MaterialBanner(
      leading: const Icon(Icons.warning_amber, color: Colors.orange),
      content: const Text('수집이 꺼져 있어요. 지금은 아무것도 기록되지 않아요.'),
      actions: [
        TextButton(onPressed: NativeBridge.openAccessibilitySettings, child: const Text('켜기')),
      ],
    );
  }

  Widget _list() {
    if (_items.isEmpty) {
      return const Center(child: Text('아직 수집된 게 없어요.\n설정에서 서비스와 앱을 켜 주세요.', textAlign: TextAlign.center));
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView.separated(
        itemCount: _items.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (_, i) => _tile(_items[i]),
      ),
    );
  }

  Widget _tile(Capture c) {
    final sub = [
      appName(c.pkg),
      if (c.author != null) c.author!,
      if (c.domain != null) c.domain!,
      _ago(c.ts),
    ].join(' · ');
    return ListTile(
      title: Text(c.title ?? '(내용 저장 안 함)', maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        c.summary == null ? sub : '$sub\n${c.summary}',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return '방금';
    if (d.inHours < 1) return '${d.inMinutes}분 전';
    if (d.inDays < 1) return '${d.inHours}시간 전';
    return '${d.inDays}일 전';
  }
}
