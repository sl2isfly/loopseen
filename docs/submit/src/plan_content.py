import json, os
COVER = {'작품명 작성': '룹시 (Loop&seen)', '홍길동1, 홍길동2': '박병욱'}
BODY = json.load(open(os.path.join(os.path.dirname(__file__), 'plan_content.json'), encoding='utf-8'))
