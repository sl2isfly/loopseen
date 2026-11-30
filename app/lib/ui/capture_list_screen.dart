import 'dart:async';

import 'package:flutter/material.dart';

import '../data/capture.dart';
import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../data/supported_apps.dart';
import '../logic/embedding_service.dart';
import '../logic/record_filter.dart';
import '../logic/task_service.dart';
import 'search_screen.dart';
import 'task_screen.dart';
import 'settings_screen.dart';
import 'task_detail_screen.dart';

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
  List<Capture> _rows = []; // 치운 것 뺀 전부
  List<Capture> _items = []; // 지금 보기에 맞는 것
  RecordView _view = RecordView.sought;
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
    // 치운 행은 기록에서도 뺌(홈에서 치운 것 포함). 되돌리면 다시 보임
    final states = await widget.repo.taskStates();
    final items = [for (final c in await widget.repo.recent(limit: 3000)) if (states[c.id]?.$2 != true) c];
    final on = await NativeBridge.isServiceEnabled();
    if (mounted) {
      setState(() {
        _rows = items;
        _items = filterRecords(_rows, _view);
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
          _chips(),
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

  // 쇼츠·피드까지 다 뜨면 찾던 게 묻힘 → 기본은 찾아본 것만(지우지 않고 가리기만)
  Widget _chips() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Row(children: [
        for (final v in RecordView.values) ...[
          ChoiceChip(
            label: Text(v.label),
            selected: _view == v,
            onSelected: (_) => setState(() {
              _view = v;
              _items = filterRecords(_rows, v);
            }),
          ),
          const SizedBox(width: 8),
        ],
      ]),
    );
  }

  Widget _list() {
    if (_items.isEmpty) {
      final msg = _rows.isEmpty ? '아직 수집된 게 없어요.\n설정에서 서비스와 앱을 켜 주세요.' : '${_view.label} 없음\n다른 보기에는 기록이 있어요.';
      return Center(child: Text(msg, textAlign: TextAlign.center));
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
      onTap: () => _open(c),
      onLongPress: () => _menu(c),
    );
  }

  /// 이 행이 든 작업 (최근 14일 밖이거나 제목 없는 행이면 null)
  Future<TaskGroup?> _taskOf(Capture c) async {
    for (final t in await widget.tasks.load()) {
      if (t.ids.contains(c.id)) return t;
    }
    return null;
  }

  // 누르면 그 행이 든 작업 상세, 작업이 없으면 원래 앱 (검색 화면과 같은 길)
  Future<void> _open(Capture c) async {
    final t = await _taskOf(c);
    if (!mounted) return;
    if (t == null) {
      if (c.title == null) return; // 민감 앱 시각만 남은 행: 열 것이 없음
      final ok = await NativeBridge.openSource(pkg: c.pkg, title: c.title!, author: c.author, domain: c.domain, url: c.url);
      if (ok) widget.repo.logUse(Use.open);
      if (!ok && mounted) _toast('원래 앱을 열지 못했어요');
      return;
    }
    final u = await widget.tasks.detailOf(t);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TaskDetailScreen(task: u, tasks: widget.tasks)));
    if (mounted) _reload();
  }

  // 길게 누르면 치우기: 그 행이 든 작업을 통째로(홈 치우기와 같음), 작업이 없으면 그 행만
  Future<void> _menu(Capture c) async {
    final pick = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.close),
          title: const Text('치우기'),
          subtitle: const Text('이어보기·기록에서 빼요. 새로 보면 다시 떠요.'),
          onTap: () => Navigator.of(ctx).pop(true),
        ),
      ),
    );
    if (pick != true) return;
    final t = await _taskOf(c);
    final ids = t?.ids ?? [c.id];
    await widget.repo.setDismissed(ids, true);
    widget.repo.logUse(Use.dismiss);
    await _reload();
    _toast(t == null ? '치웠어요' : '작업째 치웠어요 (${ids.length}개)', undo: () async {
      await widget.repo.setDismissed(ids, false);
      _reload();
    });
  }

  void _toast(String msg, {VoidCallback? undo}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        action: undo == null ? null : SnackBarAction(label: '되돌리기', onPressed: undo),
      ));
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return '방금';
    if (d.inHours < 1) return '${d.inMinutes}분 전';
    if (d.inDays < 1) return '${d.inHours}시간 전';
    return '${d.inDays}일 전';
  }
}
