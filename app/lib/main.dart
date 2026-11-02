import 'package:flutter/material.dart';

import 'data/capture_repository.dart';
import 'data/native_bridge.dart';
import 'logic/embedding_service.dart';
import 'logic/task_service.dart';
import 'ui/home_screen.dart';
import 'ui/tokens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = CaptureRepository();
  await repo.open(await NativeBridge.dbPath(), password: await NativeBridge.dbKey());
  await EmbeddingService.initialize();
  final embed = EmbeddingService(repo);
  await embed.load();
  final dark = await NativeBridge.forceDark();
  runApp(LoopseenApp(repo: repo, embed: embed, tasks: TaskService(repo), forceDark: dark));
}

class LoopseenApp extends StatelessWidget {
  final CaptureRepository repo;
  final EmbeddingService embed;
  final TaskService tasks;
  final bool forceDark;
  const LoopseenApp({super.key, required this.repo, required this.embed, required this.tasks, this.forceDark = false});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '룹시',
      theme: T.theme(false),
      darkTheme: T.theme(true),
      themeMode: forceDark ? ThemeMode.dark : ThemeMode.system,
      // 토큰(T)이 시스템 다크 모드를 따르게. 테마가 바뀌면 builder가 다시 불림
      builder: (context, child) {
        T.dark = Theme.of(context).brightness == Brightness.dark;
        return child!;
      },
      home: HomeScreen(repo: repo, embed: embed, tasks: tasks),
    );
  }
}
