"""Synthetic training data for the todo/done/none classifier. No real chat text."""
import os
import random

LABELS = ("todo", "done", "none")
SEED = 7

HERE = os.path.dirname(os.path.abspath(__file__))
SCORE_OUT = os.path.join(HERE, "..", "..", "android", "app", "src", "test", "resources",
                         "todo_clf", "score_variants.tsv")

# verb key -> (base, need, past, promise, imperative)
VERBS = {
    "buy": ("사", "사야", "샀", "살게", "사와"),
    "send": ("보내", "보내야", "보냈", "보낼게", "보내"),
    "submit": ("내", "내야", "냈", "낼게", "내"),
    "pick": ("찾", "찾아야", "찾았", "찾을게", "찾아와"),
    "eat": ("먹", "먹어야", "먹었", "먹을게", "먹어"),
    "pack": ("챙기", "챙겨야", "챙겼", "챙길게", "챙겨"),
    "do": ("하", "해야", "했", "할게", "해"),
    "bring": ("가져오", "가져와야", "가져왔", "가져올게", "가져와"),
    "check": ("확인하", "확인해야", "확인했", "확인할게", "확인해"),
}
PAIRS = [
    ("우유", "buy"), ("휴지", "buy"), ("계란", "buy"), ("라면", "buy"), ("물", "buy"),
    ("빵", "buy"), ("쌀", "buy"), ("샴푸", "buy"), ("건전지", "buy"), ("선물", "buy"),
    ("서류", "send"), ("파일", "send"), ("사진", "send"), ("자료", "send"), ("링크", "send"),
    ("과제", "submit"), ("보고서", "submit"), ("신청서", "submit"), ("레포트", "submit"),
    ("서류", "submit"), ("회비", "submit"),
    ("택배", "pick"), ("세탁물", "pick"), ("안경", "pick"), ("신분증", "pick"),
    ("약", "eat"), ("비타민", "eat"), ("영양제", "eat"),
    ("우산", "pack"), ("충전기", "pack"), ("지갑", "pack"), ("노트북", "pack"),
    ("이어폰", "pack"), ("도시락", "pack"),
    ("빨래", "do"), ("설거지", "do"), ("청소", "do"), ("예약", "do"), ("공부", "do"),
    ("책", "bring"), ("교재", "bring"), ("노트", "bring"),
    ("공지", "check"), ("메일", "check"), ("일정", "check"), ("시간표", "check"),
]
TIMES = ["", "이따 ", "내일 ", "나중에 ", "오늘 ", "집 가서 ", "수업 끝나고 ", "퇴근하고 "]
PAST_PRE = ["", "", "방금 ", "아까 ", "이미 ", "다 "]

FIXED_TODO = [
    "이따 보낼게", "이따 자야겠다", "좀 이따 자야겠다", "이따 씻어야겠다", "나중에 쉬어야겠다",
    "이따 연락할게", "이따 전화할게", "이따 얘기할게", "이따 말해줄게", "내일 얘기해야겠다",
    "이따 밥 먹어야겠다", "이따 해야겠다", "나중에 할게", "내일 해야 돼", "집 가서 해야지 않겠다",
    "이따 보내야 돼", "이따 알려줄게", "이따 답장할게", "좀 있다 보낼게", "곧 보낼게",
]
FIXED_DONE = ["샀어", "보냈음", "다 했으", "했어", "보냈어", "냈어", "다 했어", "끝냈어", "먹었어",
              "찾았어", "챙겼어", "확인했어", "다 샀어", "보냈당", "했음", "샀음"]
FIXED_NONE = [
    "아직 안 샀어", "아직 안 했어", "아직 안 보냈어", "안 했어", "못 했어", "살빼야지", "운동해야지",
    "ㅋㅋㅋㅋ", "ㅇㅇ", "ㅎㅎ", "그래", "알겠어", "뭐해?", "배고파", "밥 먹었어?", "오늘 날씨 좋다",
    "어디야?", "언제 와?", "진짜?", "헐", "대박", "ㅠㅠ", "고마워", "미안해", "잘 자", "좋아",
    "그러게", "나도", "아니야", "맞아", "뭐 먹지", "심심해", "졸려", "수업 언제야?",
    "다음에 보자", "잘 지내?", "그건 좀 아닌듯", "그런가", "어제 뭐했어?", "집에 가는 중",
    "지금 가는 중이야", "도착했어", "나 지금 밥 먹는 중", "영화 봤어?", "재밌더라",
    "너 어디 갔어?", "아 맞다", "몰라", "괜찮아", "ㅇㅋ", "굿", "ㅋㅋㅋ 웃겨", "와 대박이다",
    "그 사람 누구야?", "내일 비 온대", "오늘 너무 추워", "집 가고 싶다", "배불러", "커피 마실래?",
]
CHAT_TAIL = ["", " ㅋㅋ", " ㅎㅎ", "?", "!", " ㅠㅠ"]

# Scoring-only rules (from, to). `to` must never occur in generated data.
SCORE_RULES = [
    ("야 돼", "야뎀"), ("샀어", "삿어"), ("보낼게", "보낼꼐"), ("했어", "햇슴"), ("해야", "헤야"),
    ("먹었", "먹엇"), ("냈어", "냇어"), ("찾았", "찻았"), ("할게", "할깨"), ("사야", "솨야"),
    ("보냈", "보넷"), ("챙겼", "챙겻"), ("가져", "가저"), ("야겠다", "야겟다"),
]


def _todo():
    out = []
    for n, vk in PAIRS:
        base, need, past, prom, imp = VERBS[vk]
        for t in TIMES:
            out += [f"{t}{n} {need} 돼", f"{t}{n} {need}해", f"{t}{n} {need}겠다",
                    f"{t}{n} {prom}", f"{t}{n} {need} 되는데", f"{t}{n} {need} 함",
                    f"{t}{n} {need}함", f"{t}{n} {need} 하는데 까먹겠다"]
    for vk, (base, need, past, prom, imp) in VERBS.items():
        for t in TIMES:
            out += [f"{t}{prom}", f"{t}{need}겠다", f"{t}{need} 돼"]
    return out


def _done():
    out = []
    for n, vk in PAIRS:
        base, need, past, prom, imp = VERBS[vk]
        for p in PAST_PRE:
            out += [f"{p}{n} {past}어", f"{p}{n} {past}음", f"{p}{n} {past}으",
                    f"{p}{n} {past}다", f"{p}{n} {past}어요", f"{p}{n} {past}어 ㅇㅇ"]
    for vk, (base, need, past, prom, imp) in VERBS.items():
        for p in PAST_PRE:
            out += [f"{p}{past}어", f"{p}{past}음", f"{p}{past}으", f"{p}{past}어요"]
    return out


def _none():
    out = []
    for n, vk in PAIRS:
        base, need, past, prom, imp = VERBS[vk]
        out += [
            f"{n} {past}어?", f"{n} {need} 돼?", f"{n} {need}해?", f"{n} {prom}?",
            f"{n} 어디 있어?", f"{n} 언제 {past}어?", f"{n} 뭐야?",
            f"{n} {need} 했는데", f"{n} {need}했는데 까먹었다", f"{n} {past}어야 했는데",
            f"{n} 안 {base}도 돼", f"{n} {base}지 마", f"{n} {base}는 거 취소",
            f"{n} 안 {base}기로 했어", f"{n} {imp}", f"{n} {imp} 좀", f"{n} 너가 {imp}",
            f"{n} {imp}라고", f"{n} 빨리 {imp}", f"{n} {need}지", f"{n} {need}지 ㅋㅋ",
            f"아직 {n} 안 {past}어", f"{n} 아직 안 {past}어", f"{n} 못 {past}어",
            f"{n} 안 {past}음", f"{n} 아직 안 {past}음", f"{n} {past}어야 하는데 안 했어",
            f"{n} 샀어? 안 샀어?", f"{n} 있어?", f"{n} 좋아", f"{n} 어때?",
        ]
    for vk, (base, need, past, prom, imp) in VERBS.items():
        out += [f"아직 안 {past}어", f"안 {past}어", f"못 {past}어", f"{past}어?", f"{need} 돼?",
                f"{need}지", f"{imp}", f"{imp} 좀", f"{prom}?", f"{need} 했는데"]
    for s in FIXED_NONE:
        for tail in CHAT_TAIL:
            out.append(s + tail)
    return out


# ---------- round 2: hard negatives and realistic positives (written from general chat knowledge) ----------
# verb key -> (conditional "~면", noun-ish present "~ㅁ" used with a future time)
VERB_MORE = {
    "buy": ("사면", "삼"), "send": ("보내면", "보냄"), "submit": ("내면", "냄"),
    "pick": ("찾으면", "찾음"), "eat": ("먹으면", "먹음"), "pack": ("챙기면", "챙김"),
    "do": ("하면", "함"), "bring": ("가져오면", "가져옴"), "check": ("확인하면", "확인함"),
}
WHO = ["걔", "엄마", "아빠", "동생", "언니", "형", "누나", "오빠", "팀장님", "교수님", "선배", "민수",
       "지현이", "친구", "룸메", "다들", "애들"]
WHO_SUBJ = ["걔가", "엄마가", "아빠가", "동생이", "언니가", "형이", "팀장님이", "교수님이", "선배가",
            "민수가", "지현이가", "친구가", "룸메가", "애들이"]
FUTURE = ["이따 ", "내일 ", "나중에 ", "집 가서 ", "수업 끝나고 ", "퇴근하고 ", "좀 있다 ", "저녁에 ", "주말에 "]
REACTIONS = [
    "ㅇㅋ", "ㅇㅇ", "ㄱㄱ", "ㄴㄴ", "ㅇㅈ", "ㄹㅇ", "ㅋㅋ", "ㅋㅋㅋㅋㅋ", "ㅎㅎㅎ", "ㅠㅠㅠ", "ㅜㅜ",
    "알겠어", "알겠음", "알겠슴", "알겠당", "알았어", "알았음", "알았당", "알겠어요", "알겠습니당", "넵", "넹",
    "네네", "웅", "웅웅", "응응", "응", "어어", "오키", "오키오키", "오케이", "콜", "ㅇㅋㅇㅋ", "그치", "그치그치",
    "그니까", "그러니까", "그쳐", "맞아맞아", "맞지", "당연하지", "인정", "헐", "헐 대박", "대박", "미쳤다",
    "미쳤네", "레전드", "실화냐", "와", "와 미쳤다", "오", "오오", "엥", "엥 뭐야", "뭐야", "뭐임", "아하",
    "아 그렇구나", "글쿤", "그렇군", "그렇네", "아 그래?", "아 진짜?", "진짜로?", "ㄹㅇ?", "에바", "에바다",
    "개웃기네", "웃기다", "개웃겨", "ㅋㅋㅋ 미쳤다", "ㅋㅋ 대박", "ㅋㅋㅋ 아 진짜", "아니 ㅋㅋ", "몰라 ㅋㅋ",
    "됐어 됐어", "아 됐다", "됐어 그만해", "괜찮아 괜찮아", "고마워!", "땡큐", "ㄱㅅ", "감사감사", "미안미안",
    "ㅈㅅ", "수고했어", "고생했어", "잘했네", "부럽다", "좋겠다", "좋네", "굿굿", "좋아좋아", "그래그래",
    "그럼그럼", "아이고", "어휴", "하", "하..", "흠", "음..", "글쎄", "아마도", "그런 듯", "그런가 봐",
    "ㅋㅋㅋㅋ 개웃김", "와 소름", "킹받네", "어이없어", "어이없네 ㅋㅋ", "말도 안 돼", "말이 됨?",
]
EMOJI_ONLY = ["😂", "👍", "🙏", "🙏🙏", "😭", "😭😭", "❤️", "🥲", "🤣🤣", "👌", "😅", "?", "!!", "...",
              "ㅋ", "ㅎ", "ㅇ", "ㅠ", "ㅇㅇㅇ", "ㅋㅋㅋ😂", "넹😊", "웅👍", "ㅇㅋ👌"]
FEEL_PAST = ["힘들었어", "재밌었어", "좋았어", "맛있었어", "추웠어", "졸렸어", "피곤했어", "늦었어", "몰랐어",
             "깜짝 놀랐어", "웃겼어", "슬펐어", "배불렀어", "짜증났어", "신기했어", "별로였어", "어려웠어",
             "쉬웠어", "괜찮았어", "심심했어", "무서웠어", "멀었어", "길었어", "바빴어"]
FEEL_SUBJ = ["오늘 수업 ", "어제 ", "영화 ", "시험 ", "아까 ", "진짜 ", "생각보다 ", "그거 ", "오늘 ", "주말에 ",
             "알바 ", "회의 ", "거기 ", "그 식당 ", "날씨 ", "과제 좀 "]
FACTS = [
    "오늘 너무 피곤하다", "나 지금 집 가는 중", "버스 놓쳤어 ㅠ", "비 엄청 온다", "배고파 죽겠다",
    "오늘 날씨 미쳤네", "수업 휴강이래", "나 방금 일어남", "지금 카페야", "아직 회사야", "편의점 왔어",
    "나 오늘 알바임", "내일 시험임", "다음 주 축제래", "와 오늘 월급날", "벌써 금요일이네", "졸려 죽겠음",
    "어제 잠 못 잤어", "오늘 점심 별로였음", "지하철 사람 개많아", "나 감기 걸린 듯", "머리 아파",
    "요즘 너무 바빠", "그 드라마 재밌더라", "노래 좋더라", "택시 탔어", "지금 출발함", "거의 다 왔어",
    "집 도착", "방금 수업 끝남", "점심 뭐 먹었어", "오늘 개추움", "날씨 좋다 놀러 가고 싶다",
]
SOFT = ["해야 될 것 같기도 하고 모르겠다", "가야지 뭐", "해야지 뭐 어쩌겠어", "해야 되나", "해야 되나 싶다",
        "가야 되나 고민", "해야 하는 건 아는데", "해야 되는 거 아님?", "할 수도 있고", "갈 수도 있고 안 갈 수도",
        "해야 되는데 귀찮다 그냥 안 할래", "할 사람?", "누가 하냐", "해야 될까", "하든가 말든가", "그냥 하지 말까",
        "해야 할 이유가 없음", "안 해도 될 듯", "굳이 해야 되나", "하긴 해야 되는데 모르겠다"]
PLANS = ["주말에 영화나 볼까", "나중에 여행 가고 싶다", "언젠가 제주도 가고 싶음", "방학 때 뭐 하지",
         "이번 주말 뭐 할지 모르겠다", "다음에 같이 밥 먹자", "언제 한번 보자", "시간 되면 놀러 와",
         "운동 시작해 볼까 생각 중", "머리 자를까 말까", "알바 그만둘까", "폰 바꾸고 싶다", "노트북 사고 싶다",
         "올해는 진짜 운동해야지", "담부턴 일찍 자야지", "다음엔 미리 해야지", "이번엔 진짜 공부해야지",
         "내일부터 다이어트 시작", "앞으로 일찍 일어나야지", "이제 커피 끊어야지", "저축 좀 해야지",
         "카톡 좀 덜 해야지", "게임 줄여야지", "다음 학기엔 열심히 해야지"]
RUNON_PRE = ["오늘 진짜 피곤했는데 ", "아 맞다 그거 말하려고 했는데 ", "아 근데 ", "아 그리고 ", "아 진짜 ",
             "ㅋㅋㅋ 아 맞다 ", "헐 맞다 ", "아 깜빡할 뻔 ", "아까 생각났는데 ", "수업 듣다가 생각났는데 ",
             "아 오늘 너무 바빴는데 ", "ㅇㅇ 그리고 ", "아 참 ", "그건 그렇고 ", "근데 나 "]
LAUGH = ["", " ㅋㅋ", " ㅋㅋㅋ", " ㅎㅎ", " ㅠㅠ", " 😂", " 🙏", "!!", " ㅜ", "~"]


def _hard_none():
    """Hard negatives: questions/orders to the other person, others' obligations, regret,
    wishes, hedges, reactions, facts. Families -> list of lists."""
    fam = {k: [] for k in ("ask", "order", "other", "regret", "wish", "soft", "react", "fact", "short",
                           "doneneg", "plan", "narr")}
    for n, vk in PAIRS:
        base, need, past, prom, imp = VERBS[vk]
        cond, _ = VERB_MORE[vk]
        cand = prom[:-1]  # 살 / 보낼 / 낼 ...
        fam["ask"] += [f"너 {n} {past}어?", f"너 {n} {past}냐", f"{n} {past}니", f"{n} {past}나?",
                       f"{n} 언제 {need} 돼?", f"{n} 언제까지 {need} 돼", f"{n} 꼭 {need} 돼?",
                       f"{n} {need} 되는 거야?", f"{n} 누가 {need} 돼", f"{n} {need} 돼 말아",
                       f"{n} {need}됨?", f"{n} {need}함?", f"{n} {past}엉?", f"{n} {past}음?",
                       f"너 {n} {prom}?", f"{n} 오늘까지 {need} 되지 않아?", f"{n} {past}는지 알아?",
                       f"너 {n} {need} 되는 거 알지", f"{n} 몇 시까지 {need} 됨"]
        fam["order"] += [f"너 {n} {need} 돼", f"너가 {n} {need}지", f"니가 {n} {need}함", f"너도 {n} {need} 됨",
                         f"{n} {imp}줘", f"{n} 좀 {imp}줘", f"{n} {imp}주라", f"{n} {imp}줄래",
                         f"{n} {imp}주면 안 돼?", f"너 {n} 빨리 {imp}", f"{n} 너가 좀 {imp}",
                         f"{n} {imp}달라고", f"{n} {base}라고 했잖아", f"너 {n} 안 {past}으면 혼난다",
                         f"{n} 니가 {prom[:-1]}래?", f"{n} {imp}줘 제발"]
        for w in rng_pick(WHO, 4, n + vk):
            fam["other"] += [f"{w} {n} {need} 된대", f"{w} 내일 {n} {need} 한대", f"{w}도 {n} {need} 된다던데"]
        for w in rng_pick(WHO_SUBJ, 4, n + vk + "s"):
            fam["other"] += [f"{w} {n} {need} 된다고 함", f"{w} {n} {prom[:-1]} 거래", f"{w} {n} {past}대",
                             f"{w} {n} {past}다던데"]
        fam["regret"] += [f"{n} {need} 했었는데", f"{n} 미리 {cand}걸", f"{n} 그때 {cand}걸",
                          f"아 {n} {cand}걸 그랬다", f"{n} {past}어야 됐는데", f"{n} 진작 {past}어야지",
                          f"{n} {past}어야 됐어 ㅠ", f"{n} 먼저 {cand}걸 ㅠㅠ"]
        fam["wish"] += [f"{n} {cond} 좋겠다", f"{n} 누가 {cond} 좋겠다", f"{n} {cand}까", f"{n} {cand}까 말까",
                        f"{n} {cand}까 고민중", f"{n} {cand}까 하다가 말았어", f"{n} {cond} 어떡하지",
                        f"{n} 그냥 {cand}까 봐", f"{n} {cond} 안 되나", f"{n} {cond} 되잖아",
                        f"{n} {past}으면 좋겠다", f"누가 {n} {past}으면 좋겠네", f"{n} 대신 {past}으면"]
        fam["soft"] += [f"{n} {need} 되나", f"{n} {need} 되나 모르겠네", f"{n} {need} 될 수도",
                        f"{n} 안 {need} 될 듯", f"{n} {need} 되는 줄 알았는데 아니래", f"{n} {need} 되는 거 아님",
                        f"{n} {need} 될 줄 알았네", f"{n} {need} 되면 말해", f"{n} {need} 될 때 알려줘",
                        f"{n} {need} 하는 사람?", f"{n} 굳이 {need} 되나", f"{n} {need} 되는 건 아는데 귀찮",
                        f"{n} {need} 된다는 게 말이 됨?", f"{n} 꼭 {need} 되는 건 아니래"]
        fam["doneneg"] += [f"{n} {past}던 거", f"{n} {past}던 데 어디였지", f"전에 {n} {past}던 곳",
                           f"{n} {past}었나?", f"{n} {past}는지 모르겠다", f"{n} {past}다는데",
                           f"{n} {past}다며", f"{n} {past}다고 들었어", f"{n} {past}던가", f"{n} {past}을 텐데",
                           f"{n} {past}을걸?", f"{n} {past}을 수도"]
        prog = base + "고"
        fam["narr"] += [f"나 지금 {n} {prog} 있어", f"{n} {prog} 있는 중", f"{n} {base}{'으러' if _dec(base[-1])[2] else '러'} 가는 중",
                        f"{n} {base}다가 왔어", f"어제 {n} {need} 돼서 늦었어", f"{n} {need} 돼서 바빴어",
                        f"{n} {need} 돼서 못 갔어", f"{n} {need} 된다길래 했지", f"{n} {need} 되면 어떡하지",
                        f"{n} {need} 될 때마다 귀찮아", f"원래 {n}은 미리 {need} 돼", f"{n} {need} 했던 거 기억나?",
                        f"{n} {past}는데 별로였어", f"{n} {prog} 오는 길", f"{n} {need} 되는 거 진짜 싫다",
                        f"{n} {need} 된다는 거 까먹고 있었네 ㅋㅋ 너는?", f"아까 {n} {base}는 거 봤어"]
        fam["fact"] += [f"{n} 진짜 좋더라", f"{n} 너무 비싸", f"{n} 생각보다 괜찮네", f"{n} 할인하더라",
                        f"{n} 그거 별로임", f"나 지금 {n} 보는 중", f"{n} 얘기 들었어?", f"{n} 어디서 팔아"]
    for w in WHO:
        fam["other"] += [f"{w} 내일 가야 된대", f"{w} 오늘 야근해야 된대", f"{w} 일찍 자야 된대",
                         f"{w} 병원 가야 된다던데", f"{w} 이사 가야 된대"]
    for s in FEEL_PAST:
        for p in FEEL_SUBJ:
            fam["fact"].append(p + s)
    fam["fact"] += FACTS
    fam["soft"] += SOFT
    fam["plan"] += PLANS
    fam["react"] += REACTIONS
    fam["short"] += EMOJI_ONLY
    return fam


def rng_pick(seq, k, key):
    r = random.Random(f"{SEED}:{key}")
    return r.sample(seq, k)


def _todo_extra():
    """Short clipped todos, todos with laughter/emoji around them, long run-on bubbles."""
    out = []
    for n, vk in PAIRS:
        base, need, past, prom, imp = VERBS[vk]
        _, nom = VERB_MORE[vk]
        for t in FUTURE:
            out += [f"{t}{n} {nom}", f"{t}{nom}", f"{t}{n} {need}됨", f"{t}{n} {need}대", f"{t}{n} {prom}~"]
        out += [f"{n} {need}됨", f"{need}됨", f"{n} {need} 됨 ㅠ", f"{n} {need}해 ㅠㅠ", f"{n} 꼭 {need} 돼"]
    r = random.Random(SEED + 11)
    core = _todo()
    for _ in range(1500):
        s = r.choice(core)
        k = r.random()
        if k < 0.35:
            out.append(r.choice(["ㅋㅋㅋ ", "ㅋㅋ ", "아 맞다 ", "헐 ", "ㅇㅇ ", "아 ", "ㅠㅠ ", "아맞다 "]) + s
                       + r.choice(LAUGH))
        elif k < 0.55:
            out.append(s + r.choice(LAUGH[1:]))
        else:
            out.append(r.choice(RUNON_PRE) + s + r.choice(LAUGH))
    return out


def _none_runon(fam):
    r = random.Random(SEED + 12)
    pool = fam["fact"] + fam["ask"] + fam["react"] + fam["other"] + fam["wish"] + fam["narr"]
    out = []
    for _ in range(600):
        a, b = r.choice(FACTS + REACTIONS), r.choice(pool)
        out.append(f"{a} {b}" if r.random() < 0.7 else f"{r.choice(RUNON_PRE)}{b}")
    return out


def _done_extra():
    r = random.Random(SEED + 13)
    core = _done()
    out = []
    for _ in range(500):
        s = r.choice(core)
        k = r.random()
        if k < 0.4:
            out.append(r.choice(["ㅇㅇ ", "아 ", "ㅋㅋ ", "웅 ", "넹 "]) + s + r.choice(LAUGH))
        elif k < 0.7:
            out.append(s + r.choice(LAUGH[1:]))
        else:
            out.append(r.choice(RUNON_PRE[:6] + ["오늘 진짜 정신없었는데 ", "말한 거 "]) + s)
    return out


def _dedupe_keep(seq):
    seen, out = set(), []
    for s in seq:
        if s not in seen:
            seen.add(s)
            out.append(s)
    return out


ROUND = 2  # 1 = data before the hard-negative round (kept for comparison)
# none quotas per hard family (round 2); original none pool keeps its own quota.
NONE_QUOTA = {"ask": 330, "order": 330, "other": 300, "regret": 220, "wish": 300, "soft": 300,
              "react": 140, "fact": 300, "short": 23, "doneneg": 280, "plan": 24, "runon": 300,
              "narr": 450}
TARGET = {0: 1700, 1: 1150, 2: 1100}


def _clean_pool(seq):
    return [s for s in _dedupe_keep(seq) if not any(to in s for _, to in SCORE_RULES)]


def base_sentences():
    """(base_id, sentence, label). Deterministic. Same text never has two labels."""
    rng = random.Random(SEED)
    must = {0: FIXED_TODO, 1: FIXED_DONE, 2: FIXED_NONE}
    if ROUND == 1:
        target = {0: 1000, 1: 1000, 2: 1100}
        pools = {0: _todo(), 1: _done(), 2: _none()}
    else:
        target = dict(TARGET)
        core_todo, extra_todo = _clean_pool(_todo()), _clean_pool(_todo_extra())
        rng.shuffle(core_todo)
        rng.shuffle(extra_todo)
        pools = {0: core_todo[:1000] + extra_todo, 1: _done() + _done_extra(), 2: _none()}
    chosen = {}
    for c in (0, 1, 2):
        pool = [s for s in _clean_pool(pools[c]) if s not in must[c]]
        if not (ROUND == 2 and c == 0):
            rng.shuffle(pool)
        chosen[c] = _dedupe_keep(list(must[c]) + pool[:max(0, target[c] - len(must[c]))])
    if ROUND != 1:
        fam = _hard_none()
        fam["runon"] = _none_runon(fam)
        hard = []
        for k in sorted(fam):
            pool = _clean_pool(fam[k])
            rng.shuffle(pool)
            hard += pool[:NONE_QUOTA[k]]
        chosen[2] = _dedupe_keep(chosen[2] + hard)
    count = {}
    for c in (0, 1, 2):
        for s in chosen[c]:
            count.setdefault(s, set()).add(c)
    out = []
    for c in (0, 1, 2):
        for s in chosen[c]:
            if len(count[s]) == 1:
                out.append((len(out), s, c))
    return out


# ---------- variants (training noise) ----------
_L = list("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
_V = list("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
_T = [""] + list("ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ")
_ROWS = ["ㅂㅈㄷㄱㅅㅛㅕㅑㅐㅔ", "ㅁㄴㅇㄹㅎㅗㅓㅏㅣ", "ㅋㅌㅊㅍㅠㅜㅡ"]


def _neighbors(j):
    res = []
    for ri, row in enumerate(_ROWS):
        if j in row:
            i = row.index(j)
            for d in (-1, 1):
                if 0 <= i + d < len(row):
                    res.append(row[i + d])
            for rj in (ri - 1, ri + 1):
                if 0 <= rj < len(_ROWS) and i < len(_ROWS[rj]):
                    res.append(_ROWS[rj][i])
    return res


def _dec(ch):
    o = ord(ch) - 0xAC00
    if not 0 <= o < 11172:
        return None
    return o // 588, (o % 588) // 28, o % 28


def _com(l, v, t):
    return chr(0xAC00 + (l * 21 + v) * 28 + t)


def _hangul_idx(s):
    return [i for i, c in enumerate(s) if _dec(c)]


def _op_liaison(s, rng):
    cands = [i for i in range(len(s) - 1)
             if _dec(s[i]) and _dec(s[i + 1]) and _dec(s[i])[2] and _L[_dec(s[i + 1])[0]] == "ㅇ"
             and _T[_dec(s[i])[2]] in _L]
    if not cands:
        return s
    i = rng.choice(cands)
    l, v, t = _dec(s[i])
    l2, v2, t2 = _dec(s[i + 1])
    return s[:i] + _com(l, v, 0) + _com(_L.index(_T[t]), v2, t2) + s[i + 2:]


def _op_batchim(s, rng):
    idx = _hangul_idx(s)
    if not idx:
        return s
    i = rng.choice(idx)
    l, v, t = _dec(s[i])
    if t and rng.random() < 0.6:
        t = 0
    else:
        t = rng.choice([_T.index(x) for x in ("ㅅ", "ㅆ", "ㄴ", "ㅁ", "ㄱ")]) if not t else 0
    return s[:i] + _com(l, v, t) + s[i + 1:]


def _op_vowel(s, rng):
    swaps = {"ㅐ": "ㅔ", "ㅔ": "ㅐ"}
    idx = [i for i in _hangul_idx(s) if _V[_dec(s[i])[1]] in swaps]
    if "돼" in s and rng.random() < 0.7:
        return s.replace("돼", rng.choice(["대", "되", "됌"]), 1)
    if not idx:
        return s
    i = rng.choice(idx)
    l, v, t = _dec(s[i])
    return s[:i] + _com(l, _V.index(swaps[_V[v]]), t) + s[i + 1:]


def _op_ending(s, rng):
    if s and s[-1] in "어음으다":
        return s[:-1] + rng.choice(["슨", "당", "숨", "용", "여", "으", "어", "음"])
    if s and s[-1] in "돼함게야":
        return s + rng.choice(["용", "당", "여"])
    return s


def _op_space(s, rng):
    r = rng.random()
    if r < 0.5:
        return s.replace(" ", "")
    if r < 0.75 and " " in s:
        pos = [i for i, c in enumerate(s) if c == " "]
        i = rng.choice(pos)
        return s[:i] + s[i + 1:]
    if len(s) > 2:
        i = rng.randrange(1, len(s))
        if s[i - 1] != " " and s[i] != " ":
            return s[:i] + " " + s[i:]
    return s


def _op_tail(s, rng):
    return s + rng.choice([" ㅋㅋ", "ㅋㅋ", "ㅋㅋㅋ", " ㅎㅎ", "!!", "..", " 😂", " 🙏", "ㅠㅠ", " ㅇㅇ"])


def _op_typo(s, rng):
    idx = _hangul_idx(s)
    if not idx:
        return s
    i = rng.choice(idx)
    l, v, t = _dec(s[i])
    part = rng.choice(["l", "v", "t"] if t else ["l", "v"])
    if part == "l":
        nb = [x for x in _neighbors(_L[l]) if x in _L]
        if nb:
            l = _L.index(rng.choice(nb))
    elif part == "v":
        nb = [x for x in _neighbors(_V[v]) if x in _V]
        if nb:
            v = _V.index(rng.choice(nb))
    else:
        nb = [x for x in _neighbors(_T[t]) if x in _T]
        if nb:
            t = _T.index(rng.choice(nb))
    return s[:i] + _com(l, v, t) + s[i + 1:]


_OPS = [_op_liaison, _op_batchim, _op_vowel, _op_ending, _op_space, _op_tail, _op_typo]


def train_variants(s, rng):
    """Up to 2 noisy variants of s; never contains a SCORE_RULES `to`."""
    out = []
    for _ in range(12):
        if len(out) >= 2:
            break
        t = s
        for op in rng.sample(_OPS, rng.choice([1, 1, 2])):
            t = op(t, rng)
        if t == s or t in out or not t.strip():
            continue
        if any(to in t for _, to in SCORE_RULES):
            continue
        out.append(t)
    return out


def build_rows():
    """All rows (base_id, text, label): each base plus its variants."""
    rng = random.Random(SEED + 1)
    rows = []
    for bid, s, lab in base_sentences():
        rows.append((bid, s, lab))
        for v in train_variants(s, rng):
            rows.append((bid, v, lab))
    # drop texts that appear with conflicting labels
    labs = {}
    for _, s, lab in rows:
        labs.setdefault(s, set()).add(lab)
    return [r for r in rows if len(labs[r[1]]) == 1]


def split(rows):
    ids = sorted({r[0] for r in rows})
    random.Random(SEED).shuffle(ids)
    n = len(ids)
    a, b = int(n * 0.70), int(n * 0.85)
    sets = (set(ids[:a]), set(ids[a:b]), set(ids[b:]))
    return tuple([r for r in rows if r[0] in s] for s in sets)


def _write_tsv(path, rows):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        for bid, s, lab in rows:
            f.write(f"{bid}\t{lab}\t{s}\n")


def main():
    rows = build_rows()
    tr, va, te = split(rows)
    os.makedirs(os.path.join(HERE, "data"), exist_ok=True)
    for name, part in (("train", tr), ("val", va), ("test", te)):
        _write_tsv(os.path.join(HERE, "data", name + ".tsv"), part)
    os.makedirs(os.path.dirname(SCORE_OUT), exist_ok=True)
    with open(SCORE_OUT, "w", encoding="utf-8", newline="\n") as f:
        for a, b in SCORE_RULES:
            f.write(f"{a.encode('utf-8').hex()}\t{b.encode('utf-8').hex()}\t# {a} -> {b}\n")
    print(len(rows), len(tr), len(va), len(te))


if __name__ == "__main__":
    main()
