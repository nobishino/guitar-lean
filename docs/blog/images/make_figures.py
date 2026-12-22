#!/usr/bin/env python3
"""ブログ記事の運指モデルの図（SVG）を生成する。

    python3 docs/blog/images/make_figures.py

- fits-hand.svg      : FitsHand（1音をその手の位置で押さえられるか）
- transitions.svg    : NaturalTransition（隣り合う2音の指の移り方）
- pinky-pivot.svg    : 小指を支点にした人差し指の伸縮（旧ルールと現在のルール）
- tab-plain.svg      : List Note に相当する普通の TAB 譜（B♭ c11 の11音）
- tab-fingered.svg   : List FingeredNote に相当する、指と手の位置を書き込んだ TAB 譜
- chatgpt-hard-tab.svg : ChatGPT が出した弾きにくい TAB 譜の例（2つの抜粋）
- pentatonic-boxes.svg : B♭マイナーペンタトニックの5つのボックス（白黒）
- tab-example.svg    : 3ボックスにまたがる練習フレーズの例（guitar-json c21 13 の出力）

指板は TAB と同じ向きで、上が高い弦、右へ行くほどフレットが高い。
"""
from pathlib import Path

OUT = Path(__file__).resolve().parent
NAVY = "#162945"
MUTED = "#577087"
GRID = "#b8c7d0"
GREEN = "#00796e"
MINT = "#65f1c4"
HAND = "#8ac7ff"
RED = "#c2410c"
FONT = "Noto Sans CJK JP, Hiragino Sans, Meiryo, sans-serif"


class Board:
    """弦 strings（上から）・フレット lo..hi を描く小さな指板。"""

    def __init__(self, x, y, strings, lo, hi, cell=56, row=46):
        self.x, self.y, self.strings, self.lo, self.hi = x, y, strings, lo, hi
        self.cell, self.row = cell, row
        self.e = []
        left, right = x, x + (hi - lo + 1) * cell
        for i, s in enumerate(strings):
            sy = y + i * row
            self.e.append(f'<text x="{left - 12}" y="{sy + 5}" font-size="14" fill="{MUTED}" '
                          f'text-anchor="end">{s}弦</text>')
            self.e.append(f'<line x1="{left}" y1="{sy}" x2="{right}" y2="{sy}" stroke="{MUTED}" stroke-width="1.4"/>')
        bottom = y + (len(strings) - 1) * row
        for f in range(lo, hi + 2):
            fx = left + (f - lo) * cell
            self.e.append(f'<line x1="{fx}" y1="{y - 14}" x2="{fx}" y2="{bottom + 14}" stroke="{GRID}" stroke-width="1.2"/>')
        for f in range(lo, hi + 1):
            self.e.append(f'<text x="{self.cx(f)}" y="{bottom + 34}" font-size="13" fill="{MUTED}" '
                          f'text-anchor="middle">{f}F</text>')

    def cx(self, fret):
        return self.x + (fret - self.lo + 0.5) * self.cell

    def sy(self, string):
        return self.y + self.strings.index(string) * self.row

    def hand(self, pos, label=None, color=HAND, dy=0, dashed=False):
        """人差し指の位置 pos から 3 フレット先までの「手の届く範囲」。"""
        x0 = self.x + (pos - self.lo) * self.cell + 4
        w = 4 * self.cell - 8
        top = self.y - 22 + dy
        h = (len(self.strings) - 1) * self.row + 44
        style = (f'fill="none" stroke="{MUTED}" stroke-width="2" stroke-dasharray="7 5"' if dashed
                 else f'fill="{color}" fill-opacity=".22" stroke="{color}" stroke-width="2"')
        self.e.insert(0, f'<rect x="{x0}" y="{top}" width="{w}" height="{h}" rx="12" {style}/>')
        if label:
            self.e.append(f'<text x="{x0 + 6}" y="{top - 6}" font-size="13" fill="{NAVY}">{label}</text>')

    def note(self, string, fret, finger, num=None, faded=False, cross=False):
        x, y = self.cx(fret), self.sy(string)
        op = ' opacity=".35"' if faded else ""
        fill = NAVY if finger == "index" else GREEN
        self.e.append(f'<g{op}><circle cx="{x}" cy="{y}" r="15" fill="{fill}" stroke="white" stroke-width="3"/>'
                      f'<text x="{x}" y="{y + 5}" font-size="14" font-weight="700" fill="white" '
                      f'text-anchor="middle">{"人" if finger == "index" else "小"}</text></g>')
        if num is not None:
            self.e.append(f'<text x="{x + 15}" y="{y - 14}" font-size="12" font-weight="700" fill="{MUTED}">{num}</text>')
        if cross:
            self.e.append(f'<path d="M{x - 13} {y - 13}l26 26m0 -26l-26 26" stroke="{RED}" stroke-width="3.5" '
                          f'stroke-linecap="round"/>')

    def empty(self, string, fret, text):
        x, y = self.cx(fret), self.sy(string)
        self.e.append(f'<circle cx="{x}" cy="{y}" r="14" fill="white" stroke="{GRID}" stroke-width="2" '
                      f'stroke-dasharray="4 3"/>')
        self.e.append(f'<text x="{x}" y="{y + 4}" font-size="11" fill="{MUTED}" text-anchor="middle">{text}</text>')

    def arrow(self, a, b, color=NAVY, bend=-26, dashed=False):
        (s1, f1), (s2, f2) = a, b
        x1, y1, x2, y2 = self.cx(f1), self.sy(s1), self.cx(f2), self.sy(s2)
        mx, my = (x1 + x2) / 2, (y1 + y2) / 2 + bend
        # 矢印の両端を丸の外側まで縮める（制御点の方向に半径＋余白だけ戻す）。
        def pull(px, py, gap=19):
            dx, dy = mx - px, my - py
            d = (dx * dx + dy * dy) ** 0.5 or 1
            return px + dx / d * gap, py + dy / d * gap
        x1, y1 = pull(x1, y1)
        x2, y2 = pull(x2, y2, 21)
        dash = ' stroke-dasharray="6 5"' if dashed else ""
        self.e.append(f'<path d="M{x1} {y1} Q{mx} {my} {x2} {y2}" fill="none" stroke="{color}" stroke-width="2.4"'
                      f'{dash} marker-end="url(#arrow-{"red" if color == RED else "navy"})"/>')

    def svg(self):
        return "\n".join(self.e)


def text(x, y, s, size=15, weight=400, fill=NAVY, anchor="start"):
    return (f'<text x="{x}" y="{y}" font-size="{size}" font-weight="{weight}" fill="{fill}" '
            f'text-anchor="{anchor}">{s}</text>')


def marker(name, color):
    return (f'<marker id="arrow-{name}" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="7" '
            f'markerHeight="7" orient="auto"><path d="M0 0L10 5L0 10z" fill="{color}"/></marker>')


def document(width, height, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}" width="{width}" '
            f'height="{height}" font-family="{FONT}">\n'
            f'<defs>{marker("navy", NAVY)}{marker("red", RED)}</defs>\n'
            f'<rect width="100%" height="100%" fill="white"/>\n{body}\n</svg>\n')


def fits_hand():
    b = Board(90, 120, [3], 9, 13)
    b.hand(10, "手の位置 = 10（人差し指のフレット）")
    b.note(3, 10, "index")
    b.empty(3, 11, "中指")
    b.note(3, 12, "pinky")
    b.note(3, 13, "pinky")
    body = [
        text(24, 36, "FitsHand：1音を、その手の位置で押さえられるか", 18, 700),
        b.svg(),
        text(390, 108, "人差し指 → 手の位置ちょうど（10F）", 14),
        text(390, 132, "薬指・小指 → 手の位置＋2 か ＋3（12F・13F）", 14),
        text(390, 156, "＋1（11F）は中指の場所。モデルに中指はない", 14, fill=MUTED),
        text(390, 180, "開放弦 → 0F。手の位置は問わない", 14, fill=MUTED),
    ]
    (OUT / "fits-hand.svg").write_text(document(800, 210, "\n".join(body)), encoding="utf-8")


def transitions():
    parts = [text(24, 36, "NaturalTransition：隣り合う2音の指の移り方", 18, 700)]

    def panel(px, py, title, rule, ok=True):
        parts.append(text(px, py, ("○ " if ok else "× ") + title, 16, 700, NAVY if ok else RED))
        parts.append(text(px, py + 22, rule, 13, fill=MUTED))

    # 1. 人差し指 → 薬指・小指：手の位置を保つ
    panel(24, 80, "人差し指 → 薬指・小指", "手の位置を保つ（別の弦でもよい）")
    b = Board(90, 150, [2, 3], 9, 13)
    b.hand(10)
    b.note(3, 10, "index", 1)
    b.note(2, 13, "pinky", 2)
    b.arrow((3, 10), (2, 13))
    parts.append(b.svg())

    # 2. 薬指・小指 → 人差し指：2か3フレット下へ（手の位置は ±1 まで動ける）
    panel(430, 80, "薬指・小指 → 人差し指", "2か3フレット低い所へ。手の位置は1つずれてもよい")
    b = Board(496, 150, [2, 3], 9, 14)
    b.hand(11)
    b.note(2, 13, "pinky", 1)
    b.note(3, 11, "index", 2)
    b.note(3, 10, "index", 2, faded=True)
    b.arrow((2, 13), (3, 11))
    b.arrow((2, 13), (3, 10), dashed=True, bend=-46)
    parts.append(b.svg())

    # 3. 人差し指 → 人差し指：同じ弦だけ（スライド）
    panel(24, 300, "人差し指 → 人差し指", "同じ弦の上を移るときだけ（スライド）")
    b = Board(90, 370, [2, 3], 9, 13)
    b.note(3, 10, "index", 1)
    b.note(3, 12, "index", 2)
    b.note(2, 12, "index", 2, cross=True)
    b.arrow((3, 10), (3, 12))
    parts.append(b.svg())

    # 4. 薬指・小指 → 薬指・小指：許さない
    panel(430, 300, "薬指・小指 → 薬指・小指", "続けて使わない（小指のスライドもしない）", ok=False)
    b = Board(496, 370, [2, 3], 9, 13)
    b.note(3, 12, "pinky", 1)
    b.note(3, 13, "pinky", 2, cross=True)
    b.arrow((3, 12), (3, 13), color=RED, bend=-40)
    parts.append(b.svg())

    parts.append(text(24, 512, "開放弦の前後は、指も手の位置も自由に変えてよい。"
                               "　● 人＝人差し指　● 小＝薬指・小指　枠＝手の届く範囲", 13, fill=MUTED))
    (OUT / "transitions.svg").write_text(document(840, 530, "\n".join(parts)), encoding="utf-8")


def pinky_pivot():
    parts = [text(24, 36, "小指を支点にした人差し指の伸縮", 18, 700)]
    parts.append(text(24, 80, "最初のルール：手の位置を保つ", 16, 700))
    parts.append(text(24, 102, "3弦の人差し指は 11F だけ", 13, fill=MUTED))
    b = Board(90, 160, [2, 3], 9, 14)
    b.hand(11, "手の位置 11")
    b.note(2, 13, "pinky", 1)
    b.note(3, 11, "index", 2)
    b.note(3, 10, "index", 2, faded=True, cross=True)
    b.arrow((2, 13), (3, 11))
    parts.append(b.svg())

    parts.append(text(470, 80, "今のルール：2か3フレット低い所へ", 16, 700))
    parts.append(text(470, 102, "小指の13Fを支点に、人差し指を10Fまで伸ばせる", 13, fill=MUTED))
    b = Board(536, 160, [2, 3], 9, 14)
    b.hand(11, dashed=True)
    b.hand(10, "手の位置 11 → 10", color=GREEN)
    b.note(2, 13, "pinky", 1)
    b.note(3, 11, "index", 2)
    b.note(3, 10, "index", 2)
    b.arrow((2, 13), (3, 11))
    b.arrow((2, 13), (3, 10), bend=-46)
    parts.append(b.svg())
    parts.append(text(24, 300, "小指は 13F に置いたまま。人差し指だけが 10F へ伸び、手の位置が 11 から 10 になる。"
                               "小指のスライドではない。", 13, fill=MUTED))
    (OUT / "pinky-pivot.svg").write_text(document(920, 320, "\n".join(parts)), encoding="utf-8")


# B♭ c11 の11音（tests/fixtures/phrases/bb_c11_11.json と同じ）。(弦, フレット, 指, 手の位置)
PHRASE = [(1, 6, "index", 6), (1, 9, "index", 9), (1, 11, "pinky", 9), (1, 9, "index", 9),
          (2, 11, "pinky", 9), (2, 9, "index", 9), (2, 11, "index", 11), (2, 14, "pinky", 11),
          (2, 11, "index", 11), (3, 13, "pinky", 11), (2, 11, "index", 11)]
ORANGE = "#c2410c"
ORANGE_BG = "#ffe3cc"


def tab_staff(x, y, columns, col=64, row=26, label_from=1):
    """6本の TAB 線と弦の名前。columns は列数。列 i の中心 x と弦 s の y を返す関数も返す。"""
    e = []
    right = x + columns * col + 16
    for s in range(1, 7):
        sy = y + (s - 1) * row
        e.append(f'<text x="{x - 14}" y="{sy + 5}" font-size="13" fill="{MUTED}" text-anchor="end">{s}弦</text>')
        e.append(f'<line x1="{x}" y1="{sy}" x2="{right}" y2="{sy}" stroke="{MUTED}" stroke-width="1.2"/>')
    cx = lambda i: x + 8 + (i + 0.5) * col
    sy = lambda s: y + (s - 1) * row
    return e, cx, sy


def tab_number(cx, sy, fret, color=NAVY, bg="white", bold=True):
    w = 18 + 9 * len(str(fret))
    return (f'<rect x="{cx - w / 2}" y="{sy - 12}" width="{w}" height="24" rx="6" fill="{bg}"/>'
            f'<text x="{cx}" y="{sy + 7}" font-size="19" font-weight="{700 if bold else 400}" fill="{color}" '
            f'text-anchor="middle">{fret}</text>')


def tab_plain():
    e = [text(24, 32, "List Note：普通の TAB 譜（弦とフレット）", 17, 700)]
    staff, cx, sy = tab_staff(80, 70, len(PHRASE))
    e += staff
    for i, (s, f, _, _) in enumerate(PHRASE):
        e.append(tab_number(cx(i), sy(s), f))
    (OUT / "tab-plain.svg").write_text(document(820, 230, "\n".join(e)), encoding="utf-8")


def tab_fingered():
    e = [text(24, 32, "List FingeredNote：指と手の位置まで書き込んだ TAB 譜", 17, 700)]
    staff, cx, sy = tab_staff(80, 70, len(PHRASE))
    e += staff
    finger_y, hand_y = sy(6) + 44, sy(6) + 74
    e.append(text(66, finger_y + 5, "指", 13, fill=MUTED, anchor="end"))
    e.append(text(66, hand_y + 5, "手の位置", 13, fill=MUTED, anchor="end"))
    prev = None
    for i, (s, f, finger, pos) in enumerate(PHRASE):
        color = NAVY if finger == "index" else GREEN
        e.append(tab_number(cx(i), sy(s), f, color))
        e.append(f'<circle cx="{cx(i)}" cy="{finger_y}" r="13" fill="{color}"/>'
                 f'<text x="{cx(i)}" y="{finger_y + 5}" font-size="13" font-weight="700" fill="white" '
                 f'text-anchor="middle">{"人" if finger == "index" else "小"}</text>')
        moved = prev is not None and pos != prev
        e.append(f'<text x="{cx(i)}" y="{hand_y + 6}" font-size="16" font-weight="{700 if moved else 400}" '
                 f'fill="{NAVY if moved else MUTED}" text-anchor="middle">{pos}</text>')
        if moved:
            e.append(f'<rect x="{cx(i) - 16}" y="{hand_y - 13}" width="32" height="26" rx="6" fill="none" '
                     f'stroke="{NAVY}" stroke-width="1.6"/>')
        prev = pos
    e.append(text(80, hand_y + 40, "人＝人差し指　小＝薬指・小指　手の位置＝人差し指を置くフレット（枠は手の位置が変わった所）",
                  12, fill=MUTED))
    (OUT / "tab-fingered.svg").write_text(document(820, 330, "\n".join(e)), encoding="utf-8")


def chatgpt_hard_tab():
    """ChatGPT が出した弾きにくい TAB 譜の2つの抜粋。弾きにくい音だけを強調する。"""
    examples = [
        ("例1：10音目の3弦6Fが弾きにくい", 8, [(4, 11), (4, 8), (3, 6), (4, 8), (5, 11)], 2),
        ("例2：冒頭、5弦から3弦へ移る途中の4弦11Fが弾きにくい", 1, [(5, 13), (4, 11), (3, 8), (3, 10), (3, 13)], 1),
    ]
    e = []
    y0 = 30
    for title, first, notes, hard in examples:
        e.append(text(24, y0, title, 16, 700))
        staff, cx, sy = tab_staff(80, y0 + 56, len(notes), col=96)
        for i in range(len(notes)):
            c = ORANGE if i == hard else MUTED
            e.append(f'<text x="{cx(i)}" y="{y0 + 32}" font-size="13" font-weight="{700 if i == hard else 400}" '
                     f'fill="{c}" text-anchor="middle">{first + i}音目</text>')
        e += staff
        for i, (s, f) in enumerate(notes):
            if i == hard:
                e.append(tab_number(cx(i), sy(s), f, ORANGE, ORANGE_BG))
            else:
                e.append(tab_number(cx(i), sy(s), f))
        y0 += 236
    (OUT / "chatgpt-hard-tab.svg").write_text(document(620, y0 - 20, "\n".join(e)), encoding="utf-8")


# guitar-json c21 13 の出力（B♭、ボックス2〜4、1〜3弦）。(弦, フレット)
EXAMPLE = [(2, 11), (2, 9), (2, 11), (1, 9), (1, 11), (1, 13), (1, 11), (2, 14), (2, 11), (3, 13),
           (3, 10), (3, 13), (3, 15)]


def tab_example():
    e = []
    staff, cx, sy = tab_staff(80, 30, len(EXAMPLE), col=54)
    e += staff
    for i, (s, f) in enumerate(EXAMPLE):
        e.append(tab_number(cx(i), sy(s), f))
    (OUT / "tab-example.svg").write_text(document(820, 190, "\n".join(e)), encoding="utf-8")


def pentatonic_boxes():
    """B♭マイナーペンタトニックの5つのボックスを白黒で描く。ルート（B♭）は黒丸。"""
    open_midi = {6: 40, 5: 45, 4: 50, 3: 55, 2: 59, 1: 64}
    scale = {10, 1, 3, 5, 8}
    pitches = [m for m in range(40, 100) if m % 12 in scale]
    low6 = [m for m in pitches if m >= 46][:5]  # 6弦6F（B♭）から始まる5つの開始音
    ink, line = "#111111", "#888888"
    cw, rh, gap = 36, 24, 34
    e, x = [], 40
    for k, start in enumerate(low6, 1):
        i = pitches.index(start)
        notes = []
        for j, string in enumerate([6, 5, 4, 3, 2, 1]):
            for m in pitches[i + 2 * j:i + 2 * j + 2]:
                notes.append((string, m - open_midi[string], m % 12 == 10))
        lo = min(f for _, f, _ in notes)
        hi = max(f for _, f, _ in notes)
        frets = list(range(lo, hi + 1))
        w = len(frets) * cw
        top = 60
        e.append(f'<text x="{x + w / 2}" y="32" font-size="16" font-weight="700" fill="{ink}" '
                 f'text-anchor="middle">ボックス{k}</text>')
        for s in range(1, 7):
            y = top + (s - 1) * rh
            e.append(f'<line x1="{x}" y1="{y}" x2="{x + w}" y2="{y}" stroke="{line}" stroke-width="1.2"/>')
        for n in range(len(frets) + 1):
            e.append(f'<line x1="{x + n * cw}" y1="{top}" x2="{x + n * cw}" y2="{top + 5 * rh}" '
                     f'stroke="{line}" stroke-width="1.2"/>')
        for n, f in enumerate(frets):
            e.append(f'<text x="{x + (n + 0.5) * cw}" y="{top + 5 * rh + 24}" font-size="12" fill="{ink}" '
                     f'text-anchor="middle">{f}F</text>')
        for string, f, root in notes:
            cx, cy = x + (f - lo + 0.5) * cw, top + (string - 1) * rh
            e.append(f'<circle cx="{cx}" cy="{cy}" r="8.5" fill="{ink if root else "white"}" '
                     f'stroke="{ink}" stroke-width="1.8"/>')
        if k == 1:
            for s in range(1, 7):
                e.append(f'<text x="{x - 8}" y="{top + (s - 1) * rh + 4}" font-size="11" fill="{ink}" '
                         f'text-anchor="end">{s}弦</text>')
        x += w + gap
    width = x - gap + 24
    legend_y = top + 5 * rh + 54
    e.append(f'<circle cx="48" cy="{legend_y - 4}" r="7" fill="{ink}"/>'
             f'<text x="62" y="{legend_y}" font-size="13" fill="{ink}">ルート（B♭）</text>'
             f'<circle cx="168" cy="{legend_y - 4}" r="7" fill="white" stroke="{ink}" stroke-width="1.8"/>'
             f'<text x="182" y="{legend_y}" font-size="13" fill="{ink}">そのほかのスケール音（D♭・E♭・F・A♭）</text>')
    (OUT / "pentatonic-boxes.svg").write_text(document(width, legend_y + 20, "\n".join(e)), encoding="utf-8")


if __name__ == "__main__":
    fits_hand()
    transitions()
    pinky_pivot()
    tab_plain()
    tab_fingered()
    chatgpt_hard_tab()
    tab_example()
    pentatonic_boxes()
    for name in ("fits-hand.svg", "transitions.svg", "pinky-pivot.svg", "tab-plain.svg", "tab-fingered.svg",
                 "chatgpt-hard-tab.svg", "tab-example.svg", "pentatonic-boxes.svg"):
        print(OUT / name)
