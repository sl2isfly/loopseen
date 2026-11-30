import 'package:flutter/material.dart';

import '../data/capture_repository.dart';
import '../logic/embedding_service.dart';
import '../logic/task_service.dart';
import 'capture_list_screen.dart';
import 'home_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'tokens.dart';

/// 앱의 틀: 아래 탭 넷(홈·검색·기록·설정). 전엔 홈 위쪽에 글자 없는 아이콘 셋뿐이라 처음 보면 뭐가 뭔지 몰랐음 (11-30).
/// 탭을 바꿀 때마다 그 화면을 새로 만듦: 검색 준비물(벡터)을 들고 있지 않게, 홈·기록은 돌아오면 새로 읽게.
class RootScreen extends StatefulWidget {
  final CaptureRepository repo;
  final EmbeddingService embed;
  final TaskService tasks;
  const RootScreen({super.key, required this.repo, required this.embed, required this.tasks});

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  static const _tabs = [
    (Icons.home_outlined, '홈'),
    (Icons.search, '검색'),
    (Icons.history, '기록'),
    (Icons.settings_outlined, '설정'),
  ];
  int _tab = 0;
  bool _focusSearch = false; // 홈 검색창을 눌러 들어왔을 때만 키보드를 바로 올림 (탭으로 들어오면 키보드가 탭을 가렸음)

  Widget _page() => switch (_tab) {
        1 => SearchScreen(repo: widget.repo, embed: widget.embed, tasks: widget.tasks, autofocus: _focusSearch),
        2 => CaptureListScreen(repo: widget.repo, embed: widget.embed, tasks: widget.tasks),
        3 => SettingsScreen(repo: widget.repo, embed: widget.embed, tasks: widget.tasks),
        _ => HomeScreen(
            repo: widget.repo,
            embed: widget.embed,
            tasks: widget.tasks,
            onSearch: () => setState(() {
              _tab = 1;
              _focusSearch = true;
            })),
      };

  @override
  Widget build(BuildContext context) {
    // 다른 탭에서 뒤로가기는 홈으로, 홈에서는 앱을 나감
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = 0);
      },
      child: Scaffold(
        body: KeyedSubtree(key: ValueKey(_tab), child: _page()),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(color: T.ground, border: Border(top: BorderSide(color: T.border))),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 64,
              child: Row(children: [
                for (final (i, t) in _tabs.indexed)
                  Expanded(
                    child: Semantics(
                      selected: _tab == i,
                      button: true,
                      child: InkWell(
                        onTap: () => setState(() {
                          _tab = i;
                          _focusSearch = false;
                        }),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(t.$1, size: 25, color: _tab == i ? T.text : T.faint),
                          const SizedBox(height: 3),
                          Text(t.$2,
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: _tab == i ? T.text : T.faint,
                                  fontWeight: _tab == i ? FontWeight.w700 : FontWeight.w500)),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
