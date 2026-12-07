import 'dart:async';

import 'package:flutter/material.dart';

import '../data/capture.dart';
import '../data/capture_repository.dart';
import '../data/native_bridge.dart';
import '../logic/embedding_service.dart';
import '../logic/record_filter.dart';
import '../logic/task_service.dart';
import '../logic/title_clean.dart';
import '../logic/unfinished.dart';
import 'format.dart';
import 'parts.dart';
import 'task_screen.dart';
import 'task_detail_screen.dart';
import 'tokens.dart';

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
  Set<String> _detached = {}; // 작업 상세에서 작업에서 뺀 제목 (길게 눌러 되돌릴 수 있게)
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
    final items = [for (final c in await widget.repo.recent(limit: recordCap)) if (states[c.id]?.$2 != true) c];
    final detached = await widget.tasks.detachedTitles();
    final on = await NativeBridge.isServiceEnabled();
    if (mounted) {
      setState(() {
        _detached = detached;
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
        titleSpacing: T.pad,
        title: const Text('기록'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TaskScreen(tasks: widget.tasks))),
            style: TextButton.styleFrom(foregroundColor: T.text, minimumSize: const Size(0, 44)),
            child: const Text('묶음으로 보기'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_serviceOn)
            Padding(
              padding: EdgeInsets.fromLTRB(T.pad, 4, T.pad, 8),
              child: OffNotice(onTurnOn: NativeBridge.openAccessibilitySettings),
            ),
          _chips(),
          Expanded(child: _list()),
        ],
      ),
    );
  }

  // 쇼츠·피드까지 다 뜨면 찾던 게 묻힘 → 기본은 찾아본 것만(지우지 않고 가리기만)
  Widget _chips() {
    return Padding(
      padding: EdgeInsets.fromLTRB(T.pad, 4, T.pad, 8),
      child: Row(children: [
        for (final v in RecordView.values) ...[
          Semantics(
            selected: _view == v,
            button: true,
            child: Material(
              color: _view == v ? T.primary : T.secondary,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => setState(() {
                  _view = v;
                  _items = filterRecords(_rows, v);
                }),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Text(v.label,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: _view == v ? T.onPrimary : T.text)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        const Spacer(),
        Text('${_items.length}개', style: T.meta.copyWith(fontSize: 13, fontFeatures: T.tabular)),
      ]),
    );
  }

  Widget _list() {
    if (_items.isEmpty) {
      final msg = _rows.isEmpty ? '아직 수집된 게 없어요.\n설정에서 서비스와 앱을 켜 주세요.' : '${_view.label} 없음\n다른 보기에는 기록이 있어요.';
      return Center(child: Text(msg, textAlign: TextAlign.center, style: T.meta.copyWith(fontSize: 14)));
    }
    final now = DateTime.now();
    return RefreshIndicator(
      color: T.text,
      onRefresh: _reload,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(T.pad, 0, T.pad, 24),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, i) => _tile(_items[i], now),
      ),
    );
  }

  // 한 줄: 제목, 어디서·언제, (영상이면 어디까지 봤는지 / 글이면 첫 문단)
  Widget _tile(Capture c, DateTime now) {
    final p = progressParts(c.summary);
    final third = c.summary == null ? null : (p != null ? '${p.at}까지 봄 · 전체 ${p.total}' : c.summary);
    return RowCard(
      onTap: () => _open(c),
      onLongPress: () => _menu(c),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(c.title ?? '(내용 저장 안 함)', style: T.body.copyWith(fontSize: 15), maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        Text('${sourceLine(c.pkg, c.author, c.domain)} · ${friendlyTime(c.ts, now)}',
            style: T.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (third != null) ...[
          const SizedBox(height: 2),
          Text(third, style: T.meta, maxLines: p != null ? 1 : 2, overflow: TextOverflow.ellipsis),
        ],
      ]),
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

  // 길게 누르면: 치우기(그 행이 든 작업을 통째로, 홈 치우기와 같음. 작업이 없으면 그 행만) /
  // 작업에 다시 넣기(작업 상세에서 뺀 행만) / 이 기록 지우기(이 한 줄을 완전히; 기록을 지우는 길은 여기와 설정뿐)
  Future<void> _menu(Capture c) async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.close),
            title: const Text('치우기'),
            subtitle: const Text('이어보기·기록에서 빼요. 새로 보면 다시 떠요.'),
            onTap: () => Navigator.of(ctx).pop('dismiss'),
          ),
          if (c.title != null && _detached.contains(cleanTitle(c.title!)))
            ListTile(
              leading: const Icon(Icons.undo),
              title: const Text('작업에 다시 넣기'),
              subtitle: const Text('작업에서 뺐던 걸 되돌려요. 다시 묶일 수 있어요.'),
              onTap: () => Navigator.of(ctx).pop('attach'),
            ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: T.negative),
            title: Text('이 기록 지우기', style: TextStyle(color: T.negative)),
            subtitle: const Text('이 한 줄을 폰에서 완전히 지워요. 되돌릴 수 없어요.'),
            onTap: () => Navigator.of(ctx).pop('delete'),
          ),
        ]),
      ),
    );
    if (pick == 'attach') {
      await widget.tasks.reattach(c.id, c.title!);
      await _reload();
      _toast('작업에 다시 넣었어요');
      return;
    }
    if (pick == 'delete') {
      await _delete(c);
      return;
    }
    if (pick != 'dismiss') return;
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

  // 이 한 줄(수집 기록 하나)과 그 검색용 정보를 완전히 지움. 되돌릴 수 없어서 한 번 더 물음
  Future<void> _delete(Capture c) async {
    final now = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('이 기록을 지울까요?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c.title ?? '(내용 저장 안 함)',
              style: T.body.copyWith(fontWeight: FontWeight.w600), maxLines: 3, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Text('${sourceLine(c.pkg, c.author, c.domain)} · ${friendlyTime(c.ts, now)}', style: T.meta),
          const SizedBox(height: 10),
          const Text('이 한 줄과 그 검색용 정보를 이 폰에서 지워요. 되돌릴 수 없어요.'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: T.negative),
            child: const Text('지우기'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final n = await widget.tasks.deleteRows([c.id]);
    await _reload();
    _toast(n > 0 ? '지웠어요' : '지우지 못했어요');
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
}
