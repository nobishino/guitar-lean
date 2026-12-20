#!/usr/bin/env python3
"""JSON v3 のフレーズから TAB譜・指板図の SVG を決定論的に描画する CLI。

Lean の生成器・評価関数には一切触れない。入力 JSON の string/fret/finger/position
をそのまま使って描画するだけで、音列・運指・位置を再計算したり置き換えたりしない。

使い方::

    python3 tools/render_phrase.py phrase.json
    python3 tools/render_phrase.py --root e phrase.json
    python3 tools/render_phrase.py --out-dir out --format svg,png generated-json/

単一ファイルとディレクトリ一括処理の両方に対応する。入力が JSON v3 の仕様
(docs/guitar-json.md) に反する場合は標準エラーに理由を出し、非ゼロ終了する。
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

# --- 表示仕様: 色・寸法を一元管理する -------------------------------------
NAVY = "#162945"
NAVY_LIGHT = "#577087"
GREEN_DARK = "#00796e"
GREEN_LIGHT = "#e8f5f2"
WHITE = "#ffffff"
FONT_FAMILY = "Noto Sans CJK JP, Hiragino Sans, Meiryo, sans-serif"

MARGIN_X = 48
TAB_TOP = 40
TAB_LEFT = 160
COL_W = 96
STRING_ROW_H = 37
STRING_TOP = 163
FRET_BOX_W = 46
FRET_BOX_H = 34
NAME_ROW_Y = 118
FINGER_ROW_Y = 417
POSITION_ROW_Y = 473
HAND_BOX_W = 68
HAND_BOX_H = 45
TAB_BOTTOM = 505

NECK_TOP = TAB_BOTTOM + 70
NECK_LABEL_Y = NECK_TOP + 26
NECK_STRING_TOP = NECK_TOP + 55
NECK_ROW_H = 46
NUT_W = 64
FRET_W = 66
MIN_FRET_MAX = 15

# 1〜6弦、開放弦のMIDIノート番号 (標準チューニング)
TUNING = {1: 64, 2: 59, 3: 55, 4: 50, 5: 45, 6: 40}
STRING_LABELS = {1: "E", 2: "B", 3: "G", 4: "D", 5: "A", 6: "E"}

FINGER_LABELS = {"index": "人", "pinky": "薬/小", "openString": "開放"}

# マイナーペンタトニックの音名表。キーはルートからの半音、値は (音名, ルートからの文字表記)
ROOTS = {
    "bb": {
        "pc": 10,
        "label": "B♭ マイナーペンタトニック",
        "names": {10: "B♭", 1: "D♭", 3: "E♭", 5: "F", 8: "A♭"},
    },
    "e": {
        "pc": 4,
        "label": "E マイナーペンタトニック",
        "names": {4: "E", 7: "G", 9: "A", 11: "B", 2: "D"},
    },
}

CONFIG_RE = re.compile(r"^c([1-5])([1-4])$")


class InvalidPhrase(ValueError):
    """JSON v3 の仕様を満たさない入力。"""


def esc(text: str) -> str:
    return (
        text.replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
    )


# --- 入力検証 (tests/test_guitar_json.py の規則を再利用) -------------------

def validate(data, root_pc: int, source: str):
    def fail(msg: str):
        raise InvalidPhrase(f"{source}: {msg}")

    if not isinstance(data, dict) or set(data) != {"version", "config", "length", "notes"}:
        fail("トップレベルのキーが version/config/length/notes と一致しません")
    if data.get("version") != 3:
        fail(f"version は 3 である必要があります: {data.get('version')!r}")
    config = data.get("config")
    m = CONFIG_RE.match(config) if isinstance(config, str) else None
    if not m:
        fail(f"config は c<1-5><1-4> の形式である必要があります: {config!r}")
    length = data.get("length")
    notes = data.get("notes")
    if type(length) is not int or not isinstance(notes, list):
        fail("length は整数、notes は配列である必要があります")
    if length != len(notes) or length <= 0:
        fail(f"length({length}) が notes の要素数({len(notes)})、または正の整数と一致しません")

    first_string = int(m.group(2))
    allowed_strings = set(range(first_string, first_string + 3))
    for i, n in enumerate(notes):
        if not isinstance(n, dict) or set(n) != {"string", "fret", "finger", "position"}:
            fail(f"notes[{i}] のキーが不正です")
        string, fret, finger, position = n["string"], n["fret"], n["finger"], n["position"]
        if type(string) is not int or type(fret) is not int or type(position) is not int:
            fail(f"notes[{i}] の string/fret/position は整数である必要があります")
        if string not in allowed_strings:
            fail(f"notes[{i}] の string({string}) が config({config}) と矛盾します")
        if fret < 0 or position <= 0:
            fail(f"notes[{i}] の fret/position が不正です")
        if finger == "index":
            if fret != position:
                fail(f"notes[{i}] は finger=index なので fret == position が必要です")
        elif finger == "pinky":
            if fret - position not in (2, 3):
                fail(f"notes[{i}] は finger=pinky なので fret - position が2か3である必要があります")
        elif finger == "openString":
            if fret != 0:
                fail(f"notes[{i}] は finger=openString なので fret == 0 である必要があります")
        else:
            fail(f"notes[{i}] の finger が不明です: {finger!r}")

    if {n["string"] for n in notes} != allowed_strings:
        fail(f"notes の string が config の範囲 {sorted(allowed_strings)} を使い切っていません")

    pitches = [TUNING[n["string"]] + n["fret"] for n in notes]
    if pitches[0] % 12 != root_pc or pitches[-1] % 12 != root_pc:
        fail("先頭・末尾の音がルートと一致しません。--root の指定を確認してください")
    for a, b in zip(pitches, pitches[1:]):
        if abs(a - b) not in (2, 3):
            fail("隣り合う音の音程差が2・3半音ではありません")
    for a, b in zip(notes, notes[1:]):
        fingers = (a["finger"], b["finger"])
        if fingers == ("pinky", "index"):
            if a["fret"] - b["fret"] not in (2, 3):
                fail("pinky から index への遷移が不正です")
        elif fingers == ("index", "pinky"):
            if a["position"] != b["position"]:
                fail("index から pinky への遷移で基準位置が変わっています")
        elif fingers == ("index", "index"):
            if a["string"] != b["string"]:
                fail("index から index への遷移は同じ弦である必要があります")
        # openString を含む遷移は現行の20割り当てに出現しないため検査しない。
    return config, notes


def note_name(pitch: int, root_key: str) -> str:
    pc = pitch % 12
    names = ROOTS[root_key]["names"]
    if pc not in names:
        raise InvalidPhrase(f"音 {pitch} はルート {root_key} のスケール構成音ではありません")
    octave = pitch // 12 - 1
    return f"{names[pc]}{octave}"


# --- TAB 描画 ---------------------------------------------------------------

def render_tab(notes, root_key: str, config: str, length: int) -> tuple[list[str], int]:
    root_pc = ROOTS[root_key]["pc"]
    width = TAB_LEFT + len(notes) * COL_W + MARGIN_X
    elems = []
    elems.append(f'<text x="{MARGIN_X}" y="57" font-size="32" fill="{NAVY}" '
                  f'font-weight="700" text-anchor="start">{esc(ROOTS[root_key]["label"])}</text>')
    elems.append(f'<text x="{width - MARGIN_X}" y="55" font-size="21" fill="{GREEN_DARK}" '
                  f'font-weight="700" text-anchor="end">{esc(config)}     /     {length} 音</text>')
    elems.append(f'<rect x="{MARGIN_X}" y="84" width="{width - 2 * MARGIN_X}" height="2" fill="{NAVY}"/>')

    label_x = TAB_LEFT - 72
    for s in range(1, 7):
        y = STRING_TOP + (s - 1) * STRING_ROW_H
        elems.append(f'<text x="{label_x}" y="{y + 6}" font-size="17" fill="{NAVY}" '
                     f'font-weight="500" text-anchor="middle">{STRING_LABELS[s]}</text>')
        elems.append(f'<rect x="{TAB_LEFT - 38}" y="{y}" width="{width - TAB_LEFT - MARGIN_X + 38}" '
                     f'height="1.3" fill="{NAVY_LIGHT}"/>')

    elems.append(f'<text x="{label_x}" y="{NAME_ROW_Y}" font-size="16" fill="{NAVY}" '
                 f'font-weight="500" text-anchor="middle">音名</text>')
    elems.append(f'<text x="{label_x}" y="{FINGER_ROW_Y}" font-size="18" fill="{NAVY}" '
                 f'font-weight="700" text-anchor="middle">運指</text>')
    elems.append(f'<text x="{label_x}" y="{POSITION_ROW_Y}" font-size="18" fill="{NAVY}" '
                 f'font-weight="700" text-anchor="middle">位置</text>')

    for i, n in enumerate(notes):
        cx = TAB_LEFT + i * COL_W + COL_W // 2
        string, fret, finger, position = n["string"], n["fret"], n["finger"], n["position"]
        pitch = TUNING[string] + fret
        is_root = pitch % 12 == root_pc
        y = STRING_TOP + (string - 1) * STRING_ROW_H

        elems.append(f'<text x="{cx}" y="{NAME_ROW_Y}" font-size="16" fill="{NAVY_LIGHT}" '
                     f'font-weight="500" text-anchor="middle">{esc(note_name(pitch, root_key))}</text>')

        box_x, box_y = cx - FRET_BOX_W / 2, y - FRET_BOX_H / 2 + 4
        elems.append(f'<rect x="{box_x:.1f}" y="{box_y:.1f}" width="{FRET_BOX_W}" height="{FRET_BOX_H}" fill="{WHITE}"/>')
        if is_root:
            elems.append(f'<circle cx="{cx}" cy="{box_y + FRET_BOX_H / 2:.1f}" r="22" fill="none" '
                         f'stroke="{GREEN_DARK}" stroke-width="2.5"/>')
        elems.append(f'<text x="{cx}" y="{y + 10}" font-size="29" fill="{NAVY}" '
                     f'font-weight="700" text-anchor="middle">{fret}</text>')

        changed = i == 0 or position != notes[i - 1]["position"]
        bg = GREEN_DARK if changed else GREEN_LIGHT
        fg = WHITE if changed else GREEN_DARK
        elems.append(f'<rect x="{cx - HAND_BOX_W / 2:.1f}" y="{FINGER_ROW_Y - 30}" width="{HAND_BOX_W}" '
                     f'height="{HAND_BOX_H}" rx="9" fill="{bg}"/>')
        elems.append(f'<text x="{cx}" y="{FINGER_ROW_Y + 2}" font-size="19" fill="{fg}" '
                     f'font-weight="500" text-anchor="middle">{esc(FINGER_LABELS[finger])}</text>')
        elems.append(f'<rect x="{cx - HAND_BOX_W / 2:.1f}" y="{POSITION_ROW_Y - 31}" width="{HAND_BOX_W}" '
                     f'height="{HAND_BOX_H}" rx="9" fill="{bg}"/>')
        elems.append(f'<text x="{cx}" y="{POSITION_ROW_Y + 1}" font-size="23" fill="{fg}" '
                     f'font-weight="700" text-anchor="middle">{position}</text>')
    return elems, width


# --- 指板図 描画 --------------------------------------------------------------

def render_neck(notes, root_key: str, width: int, top: int) -> tuple[list[str], int]:
    root_pc = ROOTS[root_key]["pc"]
    scale_pcs = set(ROOTS[root_key]["names"])
    fret_max = max(MIN_FRET_MAX, max((n["fret"] for n in notes), default=0))

    played = {}
    for n in notes:
        played[(n["string"], n["fret"])] = n["fret"]

    def col_x(f: int) -> float:
        if f == 0:
            return MARGIN_X + NUT_W / 2
        return MARGIN_X + NUT_W + (f - 1) * FRET_W + FRET_W / 2

    neck_width = col_x(fret_max) + FRET_W / 2 + MARGIN_X
    width = max(width, neck_width)

    elems = []
    elems.append(f'<text x="{MARGIN_X}" y="{top - 10}" font-size="22" fill="{NAVY}" '
                 f'font-weight="700" text-anchor="start">指板図</text>')
    elems.append(f'<text x="{col_x(0):.1f}" y="{NECK_LABEL_Y - NECK_TOP + top}" font-size="16" '
                 f'fill="{NAVY}" font-weight="700" text-anchor="middle">0F</text>')
    for f in range(1, fret_max + 1):
        elems.append(f'<text x="{col_x(f):.1f}" y="{NECK_LABEL_Y - NECK_TOP + top}" font-size="16" '
                     f'fill="{NAVY}" font-weight="700" text-anchor="middle">{f}F</text>')

    nut_x = MARGIN_X + NUT_W
    string_top = NECK_STRING_TOP - NECK_TOP + top
    elems.append(f'<rect x="{nut_x - 2}" y="{string_top - 14}" width="4" '
                 f'height="{5 * NECK_ROW_H + 28}" fill="{NAVY}"/>')

    for s in range(1, 7):
        y = string_top + (s - 1) * NECK_ROW_H
        elems.append(f'<text x="{MARGIN_X - 18}" y="{y + 6}" font-size="16" fill="{NAVY}" '
                     f'font-weight="700" text-anchor="end">{s}弦</text>')
        elems.append(f'<rect x="{MARGIN_X}" y="{y}" width="{neck_width - 2 * MARGIN_X}" '
                     f'height="1.3" fill="{NAVY_LIGHT}"/>')
        for f in range(0, fret_max + 1):
            pitch = TUNING[s] + f
            pc = pitch % 12
            if pc not in scale_pcs:
                continue
            cx = col_x(f)
            is_root = pc == root_pc
            is_played = (s, f) in played
            if is_root:
                elems.append(f'<circle cx="{cx:.1f}" cy="{y}" r="16" fill="none" '
                             f'stroke="{GREEN_DARK}" stroke-width="2.2"/>')
            if is_played:
                elems.append(f'<rect x="{cx - 15:.1f}" y="{y - 11}" width="30" height="22" fill="{WHITE}"/>')
                elems.append(f'<text x="{cx:.1f}" y="{y + 7}" font-size="17" fill="{NAVY}" '
                             f'font-weight="700" text-anchor="middle">{f}</text>')
            else:
                elems.append(f'<circle cx="{cx:.1f}" cy="{y}" r="6" fill="{GREEN_DARK}"/>')
    bottom = string_top + 5 * NECK_ROW_H + 24
    return elems, width, bottom


def render_svg(data: dict, root_key: str, source: str) -> str:
    root_pc = ROOTS[root_key]["pc"]
    config, notes = validate(data, root_pc, source)
    length = data["length"]

    tab_elems, tab_width = render_tab(notes, root_key, config, length)
    neck_elems, width, bottom = render_neck(notes, root_key, tab_width, NECK_TOP)
    height = bottom + MARGIN_X

    body = "\n".join(tab_elems + neck_elems)
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width:.0f} {height:.0f}" '
        f'width="{width:.0f}" height="{height:.0f}" font-family="{FONT_FAMILY}">\n'
        f'<rect width="100%" height="100%" fill="{WHITE}"/>\n'
        f"{body}\n</svg>\n"
    )


# --- CLI ---------------------------------------------------------------------

def iter_inputs(paths):
    for p in paths:
        path = Path(p)
        if path.is_dir():
            yield from sorted(path.glob("*.json"))
        else:
            yield path


def convert(svg_text: str, out_svg: Path, formats: list[str]):
    out_svg.write_text(svg_text, encoding="utf-8")
    if "png" in formats or "pdf" in formats:
        try:
            import cairosvg  # 固定バージョンの変換器。requirements.txt で版を固定する。
        except ImportError as e:
            raise InvalidPhrase(
                "png/pdf への変換には cairosvg が必要です。"
                "pip install -r tools/requirements.txt を実行してください"
            ) from e

        if "png" in formats:
            cairosvg.svg2png(bytestring=svg_text.encode("utf-8"), write_to=str(out_svg.with_suffix(".png")))
        if "pdf" in formats:
            cairosvg.svg2pdf(bytestring=svg_text.encode("utf-8"), write_to=str(out_svg.with_suffix(".pdf")))


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs", nargs="+", help="JSON v3 ファイルまたはディレクトリ")
    parser.add_argument("--root", choices=sorted(ROOTS), default="bb", help="スケールのルート (既定: bb)")
    parser.add_argument("--out-dir", type=Path, default=None, help="出力先ディレクトリ (既定: 入力と同じ場所)")
    parser.add_argument("--format", default="svg", help="svg,png,pdf をカンマ区切りで指定")
    args = parser.parse_args(argv)
    formats = [f.strip() for f in args.format.split(",") if f.strip()]

    files = list(iter_inputs(args.inputs))
    if not files:
        print("入力ファイルが見つかりません", file=sys.stderr)
        return 1

    for path in files:
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            svg_text = render_svg(data, args.root, str(path))
        except (InvalidPhrase, json.JSONDecodeError) as e:
            print(f"不正な入力です: {e}", file=sys.stderr)
            return 1
        out_dir = args.out_dir or path.parent
        out_dir.mkdir(parents=True, exist_ok=True)
        out_svg = out_dir / (path.stem + ".svg")
        try:
            convert(svg_text, out_svg, formats)
        except InvalidPhrase as e:
            print(f"変換エラー: {e}", file=sys.stderr)
            return 1
        print(f"{path} -> {out_svg}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
