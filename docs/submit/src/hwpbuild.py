"""양식 hwp를 열어 표지 글자를 바꾸고, 본문을 한글 COM으로 직접 써 넣는다."""
import os, re, sys
import win32com.client as win32

SP = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SP)
from plan_content import COVER, BODY  # noqa: E402

FONT = '맑은 고딕'
TEAL = (0x0F, 0x76, 0x6E)
INK = (0x1F, 0x29, 0x33)
MUTE = (0x5B, 0x66, 0x70)
HEAD_FILL = TEAL
FIRST_FILL = (0xE6, 0xF2, 0xF0)
ZEBRA = (0xF7, 0xF9, 0xFA)
BODY_W = float(os.environ.get('BODY_W', '150'))

hwp = win32.gencache.EnsureDispatch('HWPFrame.HwpObject')
hwp.XHwpWindows.Item(0).Visible = False
hwp.RegisterModule('FilePathCheckDLL', 'FilePathCheckerModule')
hwp.SetMessageBoxMode(0x2FFF1)  # 대화상자는 자동으로 기본 답
assert hwp.Open(os.path.join(SP, 'template.hwp'), 'HWP', 'forceopen:true')

HA, HP = hwp.HAction, hwp.HParameterSet


def rgb(c):
    return hwp.RGBColor(*c)


def char(size=10.5, bold=False, color=INK, font=FONT):
    cs = HP.HCharShape
    HA.GetDefault('CharShape', cs.HSet)
    for k in ('FaceNameHangul', 'FaceNameLatin', 'FaceNameHanja', 'FaceNameJapanese', 'FaceNameOther', 'FaceNameSymbol', 'FaceNameUser'):
        setattr(cs, k, font)
    for k in ('FontTypeHangul', 'FontTypeLatin', 'FontTypeHanja', 'FontTypeJapanese', 'FontTypeOther', 'FontTypeSymbol', 'FontTypeUser'):
        setattr(cs, k, 1)
    cs.Height = int(size * 100)
    cs.Bold = 1 if bold else 0
    cs.Italic = 0
    cs.TextColor = rgb(color)
    HA.Execute('CharShape', cs.HSet)


def para(align='justify', left=0, indent=0, before=0, after=0, line=160, keep_next=False):
    ps = HP.HParaShape
    HA.GetDefault('ParagraphShape', ps.HSet)
    ps.AlignType = {'justify': 0, 'left': 1, 'right': 2, 'center': 3}[align]
    ps.LeftMargin = int(left * 200)     # pt → (HWPUNIT*2)
    ps.Indentation = int(indent * 200)
    ps.PrevSpacing = int(before * 200)
    ps.NextSpacing = int(after * 200)
    ps.LineSpacingType = 0
    ps.LineSpacing = line
    ps.KeepWithNext = 1 if keep_next else 0
    HA.Execute('ParagraphShape', ps.HSet)


def text(s):
    it = HP.HInsertText
    HA.GetDefault('InsertText', it.HSet)
    it.Text = s
    HA.Execute('InsertText', it.HSet)


def brk():
    hwp.Run('BreakPara')


def rich(s, size=10.5, color=INK, bold_all=False):
    """'**앞**나머지'면 앞부분만 굵게."""
    m = re.match(r'^\*\*(.+?)\*\*(.*)$', s, re.S)
    if m and not bold_all:
        char(size, True, color); text(m.group(1))
        char(size, False, color); text(m.group(2))
    else:
        char(size, bold_all, color); text(s)


def cell_fill(c):
    hwp.Run('TableCellBlock')
    cb = HP.HCellBorderFill
    HA.GetDefault('CellBorderFill', cb.HSet)
    cb.FillAttr.type = hwp.BrushType('NullBrush|WinBrush')
    cb.FillAttr.WinBrushFaceColor = rgb(c)
    cb.FillAttr.WinBrushHatchColor = rgb(c)
    cb.FillAttr.WinBrushFaceStyle = hwp.HatchStyle('None')
    cb.FillAttr.WindowsBrush = 1
    HA.Execute('CellBorderFill', cb.HSet)
    hwp.Run('Cancel')


def table(headers, rows, widths, first_col=True):
    scale = BODY_W / sum(widths)
    widths = [w * scale for w in widths]
    para('center', before=4, after=0, line=130, keep_next=True)
    tc = HP.HTableCreation
    HA.GetDefault('TableCreate', tc.HSet)
    tc.Rows = len(rows) + 1
    tc.Cols = len(headers)
    tc.WidthType = 2
    tc.HeightType = 0
    tc.WidthValue = hwp.MiliToHwpUnit(BODY_W)
    tc.CreateItemArray('ColWidth', len(headers))
    for i, w in enumerate(widths):
        tc.ColWidth.SetItem(i, hwp.MiliToHwpUnit(w - 3.6))
    tc.TableProperties.TreatAsChar = 1
    tc.TableProperties.Width = hwp.MiliToHwpUnit(BODY_W)
    HA.Execute('TableCreate', tc.HSet)
    all_rows = [headers] + rows
    for r, row in enumerate(all_rows):
        for c, val in enumerate(row):
            head = r == 0
            lines = str(val).split('\n')
            para('center' if head else 'left', line=150, before=3, after=3)
            for li, line in enumerate(lines):
                if li:
                    brk()
                if head:
                    rich(line, 9.5, (255, 255, 255), bold_all=True)
                else:
                    rich(line, 9.5, INK, bold_all=(c == 0 and first_col))
            if head:
                cell_fill(HEAD_FILL)
            elif c == 0 and first_col:
                cell_fill(FIRST_FILL)
            elif r % 2 == 0:
                cell_fill(ZEBRA)
            if not (r == len(all_rows) - 1 and c == len(row) - 1):
                hwp.Run('TableRightCell')
    hwp.Run('Cancel')
    hwp.Run('MoveDocEnd')
    brk()


# ── 표지 글자 바꾸기 ──
def replace(old, new):
    fr = HP.HFindReplace
    HA.GetDefault('AllReplace', fr.HSet)
    fr.FindString = old
    fr.ReplaceString = new
    fr.IgnoreMessage = 1
    fr.Direction = 0
    HA.Execute('AllReplace', fr.HSet)


for old, new in COVER.items():
    replace(old, new)

# ── 표지 뒤 본문 양식 지우기: "1. 작품배경"부터 끝까지 ──
fr = HP.HFindReplace
HA.GetDefault('RepeatFind', fr.HSet)
hwp.Run('MoveDocBegin')
fr.FindString = '1. 작품배경'
fr.IgnoreMessage = 1
fr.Direction = 0
assert HA.Execute('RepeatFind', fr.HSet), 'find failed'
hwp.Run('Cancel')
hwp.Run('MoveLineBegin')
hwp.Run('MoveSelDocEnd')
hwp.Run('Delete')

# ── 본문 ──
first = True
for item in BODY:
    kind = item[0]
    if kind == 'h1':
        if not first and item[2] if len(item) > 2 else not first:
            hwp.Run('BreakPage')
        first = False
        para('left', before=14, after=10, keep_next=True)
        char(16, True, TEAL); text(item[1]); brk()
    elif kind == 'h2':
        para('left', before=10, after=4, keep_next=True)
        char(12, True, INK); text(item[1]); brk()
    elif kind == 'p':
        para('justify', before=2, after=4, line=170)
        rich(item[1]); brk()
    elif kind == 'b':
        para('justify', left=14, indent=-14, before=2, after=3, line=170)
        char(10.5, False, TEAL); text('❍ ')
        rich(item[1]); brk()
    elif kind == 'r':
        para('left', left=14, indent=-14, before=2, after=3, line=160)
        char(10.5, False, TEAL); text('❍ ')
        rich(item[1], size=10); brk()
    elif kind == 'table':
        table(*item[1:])
    elif kind == 'cap':
        para('center', before=0, after=10)
        char(9, False, MUTE); text(item[1]); brk()
    elif kind == 'img':
        para('center', before=4, after=0)
        hwp.InsertPicture(os.path.join(SP, item[1]), True, 1, False, False, 0, item[2], item[3])
        hwp.Run('Cancel')
        hwp.Run('MoveDocEnd')
        brk()

# 쪽 번호 (아래 가운데)
pn = HP.HPageNumPos
HA.GetDefault('PageNumPos', pn.HSet)
pn.DrawPos = hwp.PageNumPosition('BottomCenter')
HA.Execute('PageNumPos', pn.HSet)

# 표지에는 쪽 번호 감추기
hwp.Run('MoveDocBegin')
ph = HP.HPageHiding
HA.GetDefault('PageHiding', ph.HSet)
ph.Fields = 32
HA.Execute('PageHiding', ph.HSet)

out = os.path.join(SP, os.environ.get('OUT', 'plan_out'))
hwp.SaveAs(out + '.hwp', 'HWP', '')
hwp.SaveAs(out + '.pdf', 'PDF', '')
print('pages', hwp.PageCount)
hwp.Clear(1)
hwp.Quit()
