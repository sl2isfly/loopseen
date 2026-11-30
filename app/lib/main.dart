import 'package:flutter/material.dart';

import 'data/capture_repository.dart';
import 'data/native_bridge.dart';
import 'logic/embedding_service.dart';
import 'logic/task_service.dart';
import 'ui/root_screen.dart';
import 'ui/onboarding_screen.dart';
import 'ui/tokens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = CaptureRepository();
  try {
    await repo.open(await NativeBridge.dbPath(), password: await NativeBridge.dbKey());
  } catch (e) {
    // 키를 못 받거나(키스토어 일시 오류 등) DB를 못 열면 첫 화면에서 멈추지 않게 안내와 다시 시도
    runApp(_OpenFailedApp(error: '$e', retry: main));
    return;
  }
  await EmbeddingService.initialize();
  final embed = EmbeddingService(repo);
  await embed.load();
  final dark = await NativeBridge.forceDark();
  final onboarded = await repo.pref('onboarded') == '1';
  runApp(LoopseenApp(repo: repo, embed: embed, tasks: TaskService(repo), forceDark: dark, onboarded: onboarded));
}

class LoopseenApp extends StatelessWidget {
  final CaptureRepository repo;
  final EmbeddingService embed;
  final TaskService tasks;
  final bool forceDark;
  final bool onboarded;
  const LoopseenApp(
      {super.key, required this.repo, required this.embed, required this.tasks, this.forceDark = false, this.onboarded = true});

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
      // 처음이면 안내부터 ("안내 봤음"은 app_prefs라 기록을 지워도 남음)
      home: onboarded
          ? RootScreen(repo: repo, embed: embed, tasks: tasks)
          : Builder(
              builder: (context) => OnboardingScreen(
                embed: embed,
                onDone: () async {
                  await repo.setPref('onboarded', '1');
                  if (!context.mounted) return;
                  Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => RootScreen(repo: repo, embed: embed, tasks: tasks)));
                },
              ),
            ),
    );
  }
}

class _OpenFailedApp extends StatelessWidget {
  final String error;
  final Future<void> Function() retry;
  const _OpenFailedApp({required this.error, required this.retry});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '룹시',
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('기록을 열지 못했어요', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                const Text('기록은 지우지 않았어요. 잠시 뒤 다시 시도해 주세요.'),
                const SizedBox(height: 8),
                Text(error, style: const TextStyle(fontSize: 12, color: Colors.grey), maxLines: 4, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 20),
                FilledButton(onPressed: retry, child: const Text('다시 시도')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
