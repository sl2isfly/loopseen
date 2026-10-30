import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _revision = '9be6e8b90982095dc05c2bd162e4b954ee4dbac7';
const _modelUrl = 'https://huggingface.co/litert-community/'
    'embeddinggemma-2-text-270m-litert-lm/resolve/$_revision/'
    'embeddinggemma-2-text-270m.litertlm';

const sampleData = '''노트북|2026 가성비 노트북 추천 TOP 10 - 대학생 노트북
노트북|갤럭시북5 프로 후기 - 무게 1.2kg 배터리 타임
노트북|LG 그램 vs 갤럭시북 비교
노트북|노트북 가격 비교 - 다나와
노트북|대학생 노트북 램 16GB 필요할까요? | 클리앙
노트북|맥북 에어 M4 개봉기
여행|유럽 2달 배낭여행 루트 추천 - 파리 로마 바르셀로나
여행|유레일 패스 가격 2026 총정리
여행|프라하 숙소 호스텔 추천 | 호스텔월드
여행|배낭여행 짐 싸기 체크리스트 40L
여행|바르셀로나 소매치기 주의 후기
여행|해외 결제 수수료 없는 체크카드 비교
플러터|Flutter 상태관리 Riverpod 입문
플러터|Flutter ListView 성능 최적화 방법
플러터|Dart 비동기 Future async await 쉽게 이해하기
플러터|플러터 앱 APK 빌드 오류 해결 gradle
플러터|Flutter SQLite sqflite 사용법
플러터|Material 3 테마 적용하기 ThemeData
운동|맨몸운동 루틴 초보 4주 프로그램
운동|푸시업 자세 교정 - 가슴 어깨 부상 방지
운동|풀업 못할 때 연습 방법 - 밴드 네거티브
운동|홈트 단백질 보충제 추천 가성비
운동|스쿼트 무릎 통증 원인과 해결
운동|턱걸이 늘리는 법
아이돌|RESCENE (리센느) 'Deja Vu' Official MV
아이돌|리센느 멤버별 안원잘부 자컨 차이 #shorts
아이돌|리센느 컴백 일정 티저 공개
아이돌|RESCENE 'Heart Drop' Dance Practice
아이돌|리센느 음방 1위 후보 - 쇼챔피언
아이돌|리센느 팬싸 후기
학교|한국폴리텍대학 인천캠퍼스 학생식당 주간 식단표
학교|폴리텍 수강신청 일정 공지
학교|도서관 열람실 좌석 예약 시간 안내
학교|일반산업안전 선택과제 제출 안내
학교|폴리텍 장학금 신청 기간 2026-2학기
학교|VR 시험 범위 정리 요약본''';

const sampleQueries = '''램 몇 기가 필요한지 얘기하던 글=>램 16GB
그램이랑 비교하던 거=>LG 그램
프랑스 이탈리아 스페인 기차 패스=>유레일
스페인 도둑 조심=>소매치기
해외에서 카드 수수료=>체크카드
Riverpod 그 영상=>Riverpod
앱 빌드가 안 돼서 찾아본 거=>빌드 오류
로컬 DB 쓰는 법=>SQLite
철봉 못 올라갈 때=>풀업
무릎 아플 때 하체 운동=>스쿼트
걔네 노래 뮤비=>Deja Vu
순위 프로그램 나온 거=>쇼챔피언
학식 뭐 나오는지=>식단표
수강 신청 언제였지=>수강신청
돈 주는 거 신청=>장학금
책 빌리는 곳 자리=>열람실
시험 범위=>VR 시험
다나와에서 가격 보던 거=>다나와
프라하에서 잘 곳=>프라하 숙소
팬 사인회 다녀온 후기=>팬싸''';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FlutterEdgeAi.initialize(
    embeddingBackends: const [LiteRtEmbeddingBackend()],
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Title Lab',
        theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
        home: const Home(),
      );
}

class Item {
  Item(this.label, this.title);
  final String label;
  final String title;
}

List<Item> parseItems(String raw) {
  final out = <Item>[];
  for (final l in raw.split('\n')) {
    final s = l.trim();
    if (s.isEmpty) continue;
    final i = s.indexOf('|');
    if (i > 0) {
      out.add(Item(s.substring(0, i).trim(), s.substring(i + 1).trim()));
    } else {
      out.add(Item('', s));
    }
  }
  return out;
}

List<double> normalize(List<double> v) {
  double n = 0;
  for (final x in v) {
    n += x * x;
  }
  n = math.sqrt(n);
  if (n == 0) return v;
  return [for (final x in v) x / n];
}

double dot(List<double> a, List<double> b) {
  double s = 0;
  for (var i = 0; i < a.length; i++) {
    s += a[i] * b[i];
  }
  return s;
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final dataCtl = TextEditingController();
  final queryCtl = TextEditingController();
  final cache = <String, List<double>>{};
  String status = '모델 확인 중…';
  int progress = 0;
  bool busy = false;
  String searchResult = '';
  String clusterResult = '';
  double threshold = 0.75;
  bool centering = true;
  bool shuffle = true;
  bool averageLink = true;
  EmbeddingModel? embedder;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sp = await SharedPreferences.getInstance();
    dataCtl.text = sp.getString('data') ?? '';
    queryCtl.text = sp.getString('queries') ?? '';
    await _refreshModel();
  }

  Future<void> _save() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('data', dataCtl.text);
    await sp.setString('queries', queryCtl.text);
  }

  Future<void> _refreshModel() async {
    try {
      if (FlutterEdgeAi.hasActiveEmbedder()) {
        embedder = await FlutterEdgeAi.getActiveEmbedder();
        setState(() => status = '모델 준비됨 (차원 ${embedder!.dimension})');
      } else {
        setState(() => status = '모델이 없습니다. 아래 버튼으로 내려받으세요.');
      }
    } catch (e) {
      setState(() => status = '모델 확인 오류: $e');
    }
  }

  Future<void> _install() async {
    setState(() {
      busy = true;
      progress = 0;
      status = '내려받는 중…';
    });
    try {
      await FlutterEdgeAi.installEmbedder()
          .modelFromNetwork(_modelUrl)
          .withModelProgress((p) => setState(() => progress = p))
          .install();
      await _refreshModel();
    } catch (e) {
      setState(() => status = '설치 오류: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  Future<List<double>> _embed(String text, TaskType t) async {
    final key = '${t.name}::$text';
    final hit = cache[key];
    if (hit != null) return hit;
    final m = embedder ?? await FlutterEdgeAi.getActiveEmbedder();
    embedder = m;
    final v = normalize(await m.embed(EmbeddingInput.text(text), taskType: t));
    cache[key] = v;
    return v;
  }

  Future<void> _runSearch() async {
    await _save();
    final items = parseItems(dataCtl.text);
    if (items.isEmpty) {
      setState(() => searchResult = '데이터 탭에 제목을 먼저 넣으세요.');
      return;
    }
    setState(() {
      busy = true;
      searchResult = '계산 중…';
    });
    try {
      final sw = Stopwatch()..start();
      final docs = <List<double>>[];
      for (final it in items) {
        docs.add(await _embed(it.title, TaskType.retrievalDocument));
      }
      final embedMs = sw.elapsedMilliseconds;
      final queries = <MapEntry<String, String>>[];
      for (final l in queryCtl.text.split('\n')) {
        final s = l.trim();
        if (s.isEmpty) continue;
        final i = s.indexOf('=>');
        if (i > 0) {
          queries.add(MapEntry(s.substring(0, i).trim(), s.substring(i + 2).trim()));
        }
      }
      var top1 = 0, top3 = 0, top5 = 0;
      final buf = StringBuffer();
      for (final q in queries) {
        final qv = await _embed(q.key, TaskType.retrievalQuery);
        final scored = <MapEntry<int, double>>[
          for (var i = 0; i < docs.length; i++) MapEntry(i, dot(qv, docs[i]))
        ]..sort((a, b) => b.value.compareTo(a.value));
        var rank = -1;
        for (var r = 0; r < scored.length; r++) {
          if (items[scored[r].key].title.contains(q.value)) {
            rank = r + 1;
            break;
          }
        }
        if (rank == 1) top1++;
        if (rank > 0 && rank <= 3) top3++;
        if (rank > 0 && rank <= 5) top5++;
        buf.writeln('${rank == 1 ? "◎" : rank > 0 && rank <= 3 ? "○" : "✕"}  "${q.key}"  → 정답 순위 ${rank > 0 ? rank : "없음"}');
        for (var r = 0; r < 3 && r < scored.length; r++) {
          buf.writeln('     ${r + 1}. ${scored[r].value.toStringAsFixed(3)}  ${items[scored[r].key].title}');
        }
      }
      final n = queries.length;
      final summary = n == 0
          ? '검색어가 없습니다. 형식: 흐릿한 검색어=>정답에 들어갈 글자'
          : '검색어 $n개 · 1위 $top1 (${(100 * top1 / n).round()}%) · 3위 안 $top3 (${(100 * top3 / n).round()}%) · 5위 안 $top5 (${(100 * top5 / n).round()}%)\n'
              '제목 ${items.length}개 임베딩 ${embedMs}ms (제목당 약 ${(embedMs / items.length).round()}ms), 전체 ${sw.elapsedMilliseconds}ms\n';
      setState(() => searchResult = '$summary\n$buf');
    } catch (e) {
      setState(() => searchResult = '오류: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  // 한 번의 기준값으로 순서대로 묶는다. 반환: 항목별 묶음 번호
  List<int> _clusterOnce(List<List<double>> vecs, double th) {
    final sums = <List<double>>[];
    final members = <int>[];
    final assign = List<int>.filled(vecs.length, -1);
    for (var i = 0; i < vecs.length; i++) {
      var best = -1;
      var bestS = -2.0;
      for (var c = 0; c < sums.length; c++) {
        final n = members[c];
        double sc;
        if (averageLink) {
          // 묶음 안 항목들과의 평균 유사도 (퍼진 묶음일수록 점수가 낮아짐)
          sc = 0;
          for (var d = 0; d < vecs[i].length; d++) {
            sc += vecs[i][d] * sums[c][d];
          }
          sc /= n;
        } else {
          final cen = normalize(sums[c]);
          sc = dot(vecs[i], cen);
        }
        if (sc > bestS) {
          bestS = sc;
          best = c;
        }
      }
      if (best >= 0 && bestS >= th) {
        members[best]++;
        for (var d = 0; d < sums[best].length; d++) {
          sums[best][d] += vecs[i][d];
        }
        assign[i] = best;
      } else {
        sums.add(List<double>.from(vecs[i]));
        members.add(1);
        assign[i] = sums.length - 1;
      }
    }
    return assign;
  }

  // 정답 그룹과 쌍 단위로 비교: [정밀도, 재현율, F1]
  List<double> _pairScore(List<Item> items, List<int> assign) {
    var tp = 0, fp = 0, fn = 0;
    for (var i = 0; i < items.length; i++) {
      for (var j = i + 1; j < items.length; j++) {
        final sameLabel = items[i].label == items[j].label;
        final sameCluster = assign[i] == assign[j];
        if (sameLabel && sameCluster) tp++;
        if (!sameLabel && sameCluster) fp++;
        if (sameLabel && !sameCluster) fn++;
      }
    }
    final p = tp + fp == 0 ? 0.0 : tp / (tp + fp);
    final r = tp + fn == 0 ? 0.0 : tp / (tp + fn);
    final f = p + r == 0 ? 0.0 : 2 * p * r / (p + r);
    return [p, r, f];
  }

  Future<({List<Item> items, List<List<double>> vecs})?> _prepareClusterData() async {
    await _save();
    var items = parseItems(dataCtl.text);
    if (items.isEmpty) {
      setState(() => clusterResult = '데이터 탭에 제목을 먼저 넣으세요.');
      return null;
    }
    if (shuffle) {
      items = List<Item>.from(items)..shuffle(math.Random(1));
    }
    final raw = <List<double>>[];
    for (final it in items) {
      raw.add(await _embed(it.title, TaskType.clustering));
    }
    if (!centering) return (items: items, vecs: raw);
    // 모든 벡터가 공통으로 가진 성분(평균)을 빼서 서로 구별되게 만든다
    final dim = raw.first.length;
    final mean = List<double>.filled(dim, 0);
    for (final v in raw) {
      for (var d = 0; d < dim; d++) {
        mean[d] += v[d] / raw.length;
      }
    }
    final centered = [
      for (final v in raw) normalize([for (var d = 0; d < dim; d++) v[d] - mean[d]])
    ];
    return (items: items, vecs: centered);
  }

  String _settingsLine() =>
      '설정: 평균 빼기 ${centering ? "켬" : "끔"} · 순서 섞기 ${shuffle ? "켬" : "끔"} · 비교 방식 ${averageLink ? "묶음 평균 유사도" : "묶음 중심 코사인"}';

  Future<void> _runCluster() async {
    setState(() {
      busy = true;
      clusterResult = '계산 중…';
    });
    try {
      final data = await _prepareClusterData();
      if (data == null) return;
      final items = data.items;
      final assign = _clusterOnce(data.vecs, threshold);
      final k = assign.reduce(math.max) + 1;
      final labeled = items.every((e) => e.label.isNotEmpty);
      final buf = StringBuffer();
      buf.writeln(_settingsLine());
      buf.writeln('기준값 ${threshold.toStringAsFixed(2)} · 묶음 $k개 · 항목 ${items.length}개');
      if (labeled) {
        final sc = _pairScore(items, assign);
        buf.writeln('정답 그룹과 비교: 정밀도 ${(100 * sc[0]).round()}% · 재현율 ${(100 * sc[1]).round()}% · F1 ${(100 * sc[2]).round()}%');
      }
      buf.writeln();
      for (var c = 0; c < k; c++) {
        final idx = [for (var i = 0; i < items.length; i++) if (assign[i] == c) i];
        buf.writeln('묶음 ${c + 1} (${idx.length}개)');
        for (final i in idx) {
          buf.writeln('   ${items[i].label.isEmpty ? "" : "[${items[i].label}] "}${items[i].title}');
        }
      }
      setState(() => clusterResult = buf.toString());
    } catch (e) {
      setState(() => clusterResult = '오류: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  // 기준값을 0.30~0.95까지 바꿔가며 F1이 가장 좋은 지점을 찾는다
  Future<void> _runSweep() async {
    setState(() {
      busy = true;
      clusterResult = '계산 중…';
    });
    try {
      final data = await _prepareClusterData();
      if (data == null) return;
      final items = data.items;
      if (!items.every((e) => e.label.isNotEmpty)) {
        setState(() => clusterResult = '자동 탐색은 모든 줄이 "그룹|제목" 형식일 때만 가능합니다.');
        return;
      }
      final buf = StringBuffer();
      buf.writeln(_settingsLine());
      buf.writeln('정답 그룹 수: ${items.map((e) => e.label).toSet().length}개');
      buf.writeln('기준값 | 묶음 수 | 정밀도 | 재현율 | F1');
      var bestF = -1.0;
      var bestT = 0.0;
      for (var t = 30; t <= 95; t += 5) {
        final th = t / 100;
        final assign = _clusterOnce(data.vecs, th);
        final k = assign.reduce(math.max) + 1;
        final sc = _pairScore(items, assign);
        if (sc[2] > bestF) {
          bestF = sc[2];
          bestT = th;
        }
        buf.writeln('${th.toStringAsFixed(2)} | $k | ${(100 * sc[0]).round()}% | ${(100 * sc[1]).round()}% | ${(100 * sc[2]).round()}%');
      }
      buf.writeln();
      buf.writeln('가장 좋은 기준값: ${bestT.toStringAsFixed(2)} (F1 ${(100 * bestF).round()}%)');
      setState(() {
        clusterResult = buf.toString();
        threshold = bestT;
      });
    } catch (e) {
      setState(() => clusterResult = '오류: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Title Lab'),
          bottom: const TabBar(tabs: [
            Tab(text: '모델'),
            Tab(text: '데이터'),
            Tab(text: '검색'),
            Tab(text: '묶기'),
          ]),
        ),
        body: TabBarView(children: [
          _modelTab(),
          _dataTab(),
          _searchTab(),
          _clusterTab(),
        ]),
      ),
    );
  }

  Widget _pad(Widget c) => Padding(padding: const EdgeInsets.all(16), child: c);

  Widget _modelTab() => _pad(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(status),
          const SizedBox(height: 12),
          if (busy) LinearProgressIndicator(value: progress / 100),
          if (busy) Text('$progress%'),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy ? null : _install,
            child: const Text('EmbeddingGemma 2 (약 165MB) 내려받기'),
          ),
          const SizedBox(height: 12),
          const Text('와이파이에서 받는 걸 권장합니다. 받은 뒤에는 인터넷 없이도 동작합니다. '
              '처음 로드할 때 캐시(약 71MB)가 한 번 더 만들어져 오래 걸릴 수 있습니다.'),
        ],
      ));

  Widget _dataTab() => _pad(Column(
        children: [
          const Text('한 줄에 하나. "그룹|제목" 형식이면 묶기 정확도를 계산합니다. 그룹 없이 제목만 써도 됩니다.'),
          const SizedBox(height: 8),
          Row(children: [
            OutlinedButton(
                onPressed: () => setState(() {
                      dataCtl.text = sampleData;
                      queryCtl.text = sampleQueries;
                      _save();
                    }),
                child: const Text('예시 불러오기')),
            const SizedBox(width: 8),
            OutlinedButton(
                onPressed: () => setState(() {
                      dataCtl.clear();
                      queryCtl.clear();
                      cache.clear();
                      _save();
                    }),
                child: const Text('비우기')),
          ]),
          const SizedBox(height: 8),
          Expanded(
            child: TextField(
              controller: dataCtl,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              onChanged: (_) => _save(),
            ),
          ),
        ],
      ));

  Widget _searchTab() => _pad(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('한 줄에 하나: 흐릿한 검색어=>정답 제목에 들어갈 글자'),
          const SizedBox(height: 8),
          SizedBox(
            height: 140,
            child: TextField(
              controller: queryCtl,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              onChanged: (_) => _save(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: busy ? null : _runSearch, child: const Text('검색 평가 실행')),
          const SizedBox(height: 8),
          Expanded(child: SingleChildScrollView(child: SelectableText(searchResult))),
        ],
      ));

  Widget _clusterTab() => _pad(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('공통 성분(평균) 빼기'),
            value: centering,
            onChanged: (v) => setState(() => centering = v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('순서 섞기 (실제 사용처럼)'),
            value: shuffle,
            onChanged: (v) => setState(() => shuffle = v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('묶음 평균 유사도로 비교 (끄면 중심 코사인)'),
            value: averageLink,
            onChanged: (v) => setState(() => averageLink = v),
          ),
          Text('같은 묶음으로 보는 기준값: ${threshold.toStringAsFixed(2)}'),
          Slider(
            value: threshold,
            min: 0.1,
            max: 0.95,
            divisions: 85,
            onChanged: (v) => setState(() => threshold = v),
          ),
          Row(children: [
            FilledButton(onPressed: busy ? null : _runCluster, child: const Text('묶기 실행')),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: busy ? null : _runSweep, child: const Text('기준값 자동 탐색')),
          ]),
          const SizedBox(height: 8),
          Expanded(child: SingleChildScrollView(child: SelectableText(clusterResult))),
        ],
      ));
}
