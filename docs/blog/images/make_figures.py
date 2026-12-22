#!/usr/bin/env python3
"""ブログ記事の運指モデルの図（SVG）を生成する。

    python3 docs/blog/images/make_figures.py

- fits-hand.svg      : FitsHand（1音をその手の位置で押さえられるか）
- transitions.svg    : NaturalTransition（隣り合う2音の指の移り方）
- pinky-pivot.svg    : 小指を支点にした人差し指の伸縮（旧ルールと現在のルール）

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


if __name__ == "__main__":
    fits_hand()
    transitions()
    pinky_pivot()
    for name in ("fits-hand.svg", "transitions.svg", "pinky-pivot.svg"):
        print(OUT / name)
