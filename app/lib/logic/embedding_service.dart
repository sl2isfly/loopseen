import 'package:flutter/foundation.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

import '../data/capture_repository.dart';
import 'default_means.dart';
import 'search_eval.dart';
import 'search_rank.dart';
import 'title_clean.dart';
import 'vectors.dart';

// legacy/title_lab과 같은 모델(EmbeddingGemma 270M, 768차원). 앱마다 저장소가 따로라 여기서 다시 받아야 함.
const _revision = '9be6e8b90982095dc05c2bd162e4b954ee4dbac7';
const _modelUrl = 'https://huggingface.co/litert-community/'
    'embeddinggemma-2-text-270m-litert-lm/resolve/$_revision/'
    'embeddinggemma-2-text-270m.litertlm';

/// 기기 안 임베딩: 모델 설치, 아직 벡터 없는 제목 채우기, 검색.
/// 수집기(Kotlin)는 글자만 저장하고, 벡터는 앱이 열려 있을 때 여기서 채운다.
class EmbeddingService extends ChangeNotifier {
  final CaptureRepository repo;
  EmbeddingService(this.repo);

  // 검색·묶기 모두 검색용 문서 벡터 하나로. 예전엔 묶기용(clustering)도 따로 만들었는데, 10-30 측정에서
  // 검색용으로 묶어도 정밀도가 더 높았고(93% vs 85%, 재현율 같음) 제목당 계산이 절반이 됨
  static const tasks = [TaskType.retrievalDocument];

  EmbeddingModel? _model;
  bool get ready => _model != null;
  double? installProgress; // 0~1, null이면 설치 중 아님
  String? error;
  bool _indexing = false;
  bool get indexing => _indexing;
  int indexed = 0; // 이번 실행 동안 새로 만든 벡터 수

  static Future<void> initialize() =>
      FlutterEdgeAi.initialize(embeddingBackends: const [LiteRtEmbeddingBackend()]);

  Future<void> load() async {
    try {
      if (FlutterEdgeAi.hasActiveEmbedder()) _model = await FlutterEdgeAi.getActiveEmbedder();
    } catch (e) {
      error = '모델 확인 오류: $e';
    }
    notifyListeners();
  }

  Future<void> install() async {
    if (installProgress != null) return;
    installProgress = 0;
    error = null;
    notifyListeners();
    try {
      await FlutterEdgeAi.installEmbedder()
          .modelFromNetwork(_modelUrl)
          .withModelProgress((p) {
            installProgress = p / 100; // 0~100(%)로 옴
            notifyListeners();
          })
          .install();
      await load();
    } catch (e) {
      error = '설치 오류: $e';
    } finally {
      installProgress = null;
      notifyListeners();
    }
    if (ready) await index();
  }

  Future<List<double>> _embed(String text, TaskType t) async =>
      normalize(await _model!.embed(EmbeddingInput.text(text), taskType: t));

  /// 짧은 문구(말해 놓은 일 등) 하나의 질의 벡터
  Future<List<double>> embedQuery(String text) => _embed(text, TaskType.retrievalQuery);

  /// 묶기·검색과 같은 방식의 평균(기록이 없으면 기본 평균)
  Future<Float32List> meanVec() async {
    final docs = await _docs();
    if (docs.isEmpty) return Float32List.fromList(defaultMeanAll);
    return Float32List.fromList(docMean(docs).toList());
  }

  /// 벡터 없는 행을 채운다. 같은 제목은 한 번만 계산 (쇼츠 다시 보기 등으로 같은 제목이 많음).
  Future<void> index() async {
    if (!ready || _indexing) return;
    _indexing = true;
    try {
      // 11-09: 해시태그·보이지 않는 글자를 뗀 제목으로 계산 (#리센느 #shorts가 뜻을 덮어서 해시태그 많은 쇼츠끼리 뭉쳤음).
      // 그 전에 원래 제목으로 계산한 벡터는 한 번 지우고 다시 계산
      if (await repo.pref('vec_clean_v1') == null) {
        for (final t in tasks) {
          final old = await repo.vectors(t.name);
          await repo.deleteVectors([for (final e in old.entries) if (cleanTitle(e.value.title) != e.value.title) e.key]);
        }
        await repo.setPref('vec_clean_v1', '1');
      }
      for (final t in tasks) {
        final known = <String, Uint8List>{
          for (final e in (await repo.vectors(t.name)).values) cleanTitle(e.title): e.vec,
        };
        // 한 제목에서 계산이 실패해도 그 뒤 기록은 계속 채움 (전엔 같은 행에서 매번 멈춰 이후 기록이 영영 안 들어갔음).
        // 실패한 행은 다음에 앱을 열 때 다시 시도
        var after = 0;
        while (true) {
          final todo = await repo.missingVectors(t.name, limit: 50, afterId: after);
          if (todo.isEmpty) break;
          after = todo.last.id;
          final out = <int, Uint8List>{};
          for (final r in todo) {
            try {
              final c = cleanTitle(r.title);
              out[r.id] = known[c] ??= encodeVec(await _embed(c, t));
            } catch (e) {
              error = '임베딩 실패(id ${r.id}): $e';
            }
          }
          await repo.putVectors(t.name, out);
          indexed += out.length;
          notifyListeners();
        }
      }
    } catch (e) {
      error = '임베딩 오류: $e';
      notifyListeners();
    } finally {
      _indexing = false;
      notifyListeners();
    }
  }

  Future<List<SearchDoc>> _docs() async => [
        for (final r in await repo.searchRows())
          SearchDoc(r['id'] as int, r['title'] as String, r['author'] as String?, r['domain'] as String?,
              decodeVec(r['vec'] as Uint8List).toList()),
      ];

  Future<List<Hit>> search(String query, {int limit = 20, RankMode mode = RankMode.hybridWeak}) async {
    if (!ready || query.trim().isEmpty) return [];
    final q = await _embed(query.trim(), TaskType.retrievalQuery);
    final ranked = rankDocs(q, query.trim(), await _docs(), mode: mode, limit: limit);
    return [for (final s in ranked) Hit(s.doc.id, s.doc.title, s.score)];
  }

  /// 개발용: search_eval 질의로 방식별 1등·3등 안 적중 수 (검색창에 "/eval")
  Future<String> evaluate() async {
    if (!ready) return '모델 없음';
    final docs = await _docs();
    final mean = docMean(docs);
    final top1 = {for (final m in RankMode.values) m: 0};
    final top3 = {for (final m in RankMode.values) m: 0};
    final misses = <String>[];
    for (final (query, answers) in searchEvalSet) {
      final q = await _embed(query, TaskType.retrievalQuery);
      for (final m in RankMode.values) {
        final r = rankDocs(q, query, docs, mode: m, limit: 3, mean: mean);
        if (r.isNotEmpty && isHit(r.first.doc.title, answers)) top1[m] = top1[m]! + 1;
        if (r.any((s) => isHit(s.doc.title, answers))) {
          top3[m] = top3[m]! + 1;
        } else if (m == RankMode.hybridWeak) {
          misses.add('$query → ${r.isEmpty ? '-' : r.first.doc.title}');
        }
      }
    }
    final n = searchEvalSet.length;
    final lines = [
      '질의 $n개, 문서 ${docs.length}개',
      for (final m in RankMode.values) '${m.name}: 1등 ${top1[m]}/$n, 3등 안 ${top3[m]}/$n',
      if (misses.isNotEmpty) '못 찾음(hybridWeak):',
      ...misses,
    ];
    debugPrint('SEARCH_EVAL\n${lines.join('\n')}');
    return lines.join('\n');
  }
}
