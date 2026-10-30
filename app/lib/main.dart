import 'package:flutter/material.dart';

import 'data/capture_repository.dart';
import 'data/native_bridge.dart';
import 'logic/embedding_service.dart';
import 'logic/task_service.dart';
import 'ui/capture_list_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = CaptureRepository();
  await repo.open(await NativeBridge.dbPath());
  await EmbeddingService.initialize();
  final embed = EmbeddingService(repo);
  await embed.load();
  runApp(LoopseenApp(repo: repo, embed: embed, tasks: TaskService(repo)));
}

class LoopseenApp extends StatelessWidget {
  final CaptureRepository repo;
  final EmbeddingService embed;
  final TaskService tasks;
  const LoopseenApp({super.key, required this.repo, required this.embed, required this.tasks});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '룹시',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      darkTheme: ThemeData(colorSchemeSeed: Colors.indigo, brightness: Brightness.dark, useMaterial3: true),
      home: CaptureListScreen(repo: repo, embed: embed, tasks: tasks),
    );
  }
}
