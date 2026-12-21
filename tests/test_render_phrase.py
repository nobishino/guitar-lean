"""tools/render_phrase.py の出力テスト。

docs/guitar-json.md の「AIに渡す描画指示」の通り、SVG に埋め込んだ data 属性
ではなく、実際に描画された文字とその座標から string/fret を
復元し、元の JSON v3 の notes と順序を含めて照合する。
"""
import xml.etree.ElementTree as ET
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import render_phrase as rp  # noqa: E402

FIXTURES = ROOT / "tests" / "fixtures" / "phrases"

TEXT_RE = re.compile(r'<text x="([-0-9.]+)" y="([-0-9.]+)"[^>]*>([^<]*)</text>')
CIRCLE_RE = re.compile(r'<circle cx="([-0-9.]+)" cy="([-0-9.]+)" r="([-0-9.]+)"[^>]*stroke="([^"]+)"')

STRING_ROW_Y = {s: rp.STRING_TOP + (s - 1) * rp.STRING_ROW_H for s in range(1, 7)}


def load(name):
    return json.loads((FIXTURES / name).read_text(encoding="utf-8"))


def svg_for(name, root):
    return rp.render_svg(load(name), root, name)


def texts(svg):
    return [(float(x), float(y), t) for x, y, t in TEXT_RE.findall(svg)]


def circles(svg):
    return [(float(x), float(y), float(r), s) for x, y, r, s in CIRCLE_RE.findall(svg)]


def recover_tab_notes(svg):
    """TAB 部分の実テキストと座標から (string, fret) を列ごとに復元する。"""

    fret_cells = []  # (x, string, fret)
    for x, y, t in texts(svg):
        for s, row_y in STRING_ROW_Y.items():
            if abs(y - (row_y + 10)) < 0.5 and t.lstrip("-").isdigit():
                fret_cells.append((x, s, int(t)))
    fret_cells.sort(key=lambda e: e[0])

    return [(s, f) for _, s, f in fret_cells]


def test_tab_round_trip_bb():
    data = load("bb_c11_11.json")
    svg = rp.render_svg(data, "bb", "bb_c11_11.json")
    recovered = recover_tab_notes(svg)
    assert recovered == [(n["string"], n["fret"]) for n in data["notes"]]


def test_tab_round_trip_e_open_string():
    data = load("e_c11_openstring_19.json")
    svg = rp.render_svg(data, "e", "e_c11_openstring_19.json")
    recovered = recover_tab_notes(svg)
    assert recovered == [(n["string"], n["fret"]) for n in data["notes"]]


def test_all_minor_pentatonic_keys():
    keys = "c cs d eb e f fs g gs a bb b".split()
    assert set(rp.ROOTS) == set(keys)
    for pc, key in enumerate(keys):
        data = load("bb_c11_11.json")
        for n in data["notes"]:
            n["fret"] += (pc - 10) % 12
            n["position"] += (pc - 10) % 12
        svg = rp.render_svg(data, key, key)
        assert rp.ROOTS[key]["pc"] == pc
        assert set(rp.ROOTS[key]["names"]) == {(pc + i) % 12 for i in (0, 3, 5, 7, 10)}
        assert rp.ROOTS[key]["label"] in svg
        assert recover_tab_notes(svg) == [(n["string"], n["fret"]) for n in data["notes"]]
        assert sum(r == 22 for _, _, r, _ in circles(svg)) == sum(
            (rp.TUNING[n["string"]] + n["fret"]) % 12 == pc for n in data["notes"])


def test_tab_root_circles_match_pitch_class():
    for name, root in (("bb_c11_11.json", "bb"), ("e_c11_openstring_19.json", "e")):
        data = load(name)
        svg = svg_for(name, root)
        root_pc = rp.ROOTS[root]["pc"]
        # 実際の数字のベースラインから円の中心を確認する（1桁・2桁・開放弦）。
        digits = [el for el in ET.fromstring(svg).findall("{*}text") if el.get("font-size") == "29"]
        expected = [
            (float(el.get("x")), float(el.get("y")) - 11)
            for el, note in zip(digits, data["notes"], strict=True)
            if (rp.TUNING[note["string"]] + note["fret"]) % 12 == root_pc
        ]
        assert [(x, y) for x, y, r, _ in circles(svg) if r == 22] == expected, name


def test_neck_covers_all_scale_tones_and_extends_beyond_15f():
    data = load("e_c11_openstring_19.json")
    svg = svg_for("e_c11_openstring_19.json", "e")
    root = "e"
    scale_pcs = set(rp.ROOTS[root]["names"])
    fret_max = max(rp.MIN_FRET_MAX, max(n["fret"] for n in data["notes"]))
    assert fret_max > 15  # このフィクスチャは15F超を含む

    played = {(n["string"], n["fret"]) for n in data["notes"]}
    doc = ET.fromstring(svg)
    left = (float(doc.get("width")) - rp.NUT_W - fret_max * rp.FRET_W) / 2
    elements = list(doc)
    dots, rings, digits = {}, {}, {}
    for i, el in enumerate(elements):
        if el.tag.endswith("}circle") and el.get("r") in ("8", "16"):
            xy = float(el.get("cx")), float(el.get("cy"))
            target = dots if el.get("r") == "8" else rings
            assert xy not in target
            target[xy] = i
        elif el.tag.endswith("}text") and el.text.isdigit() and float(el.get("y")) >= rp.NECK_STRING_TOP:
            xy = float(el.get("x")), float(el.get("y")) - 7
            assert xy not in digits
            digits[xy] = (int(el.text), i)

    for s in range(1, 7):
        y = rp.NECK_STRING_TOP + (s - 1) * rp.NECK_ROW_H
        for f in range(fret_max + 1):
            x = left + (rp.NUT_W + (f - 0.5) * rp.FRET_W if f else rp.NUT_W / 2)
            xy = x, y
            pc = (rp.TUNING[s] + f) % 12
            used = (s, f) in played
            assert (xy in dots) == (pc in scale_pcs and not used)
            assert (xy in digits) == used
            if used:
                assert digits[xy][0] == f
            assert (xy in rings) == (pc == rp.ROOTS[root]["pc"])
            if xy in rings:
                assert rings[xy] > (digits[xy][1] if used else dots[xy])


def test_centered_fret_grid():
    for name, root in (("bb_c11_11.json", "bb"), ("e_c11_openstring_19.json", "e")):
        svg = svg_for(name, root)
        assert not any(re.fullmatch(r"[0-9]+F", t) for _, _, t in texts(svg))
        doc = ET.fromstring(svg)
        width = float(doc.get("width"))
        count = max(15, max(n["fret"] for n in load(name)["notes"]))
        left = (width - count * rp.FRET_W - rp.NUT_W) / 2
        assert "指板図" not in [t for _, _, t in texts(svg)]
        frets = doc.findall("{*}line")
        assert len(frets) == count
        for f, line in enumerate(frets, 1):
            assert float(line.get("x1")) == float(line.get("x2")) == left + rp.NUT_W + f * rp.FRET_W
            assert float(line.get("y1")) == rp.NECK_STRING_TOP
            assert float(line.get("y2")) == rp.NECK_STRING_TOP + 5 * rp.NECK_ROW_H


def note_row(svg):
    return [t for _, y, t in sorted(texts(svg)) if y == rp.NAME_ROW_Y and t != "音名"]


def test_note_names_without_octave():
    svg = svg_for("bb_c11_11.json", "bb")
    assert "音名" in [t for _, _, t in texts(svg)]
    assert note_row(svg) == ["B♭", "D♭", "E♭", "D♭", "B♭", "A♭", "B♭", "D♭", "B♭", "A♭", "B♭"]
    svg = svg_for("e_c11_openstring_19.json", "e")
    assert set(note_row(svg)) == {"E", "G", "A", "B", "D"}
    assert rp.note_name(70, "bb") == "B♭" and rp.note_name(61, "bb") == "D♭"
    # 全12キーで臨時記号を保ち、数字（オクターブ）を付けない。
    for pc, (key, spelling) in enumerate(rp.SPELLINGS.items()):
        data = load("bb_c11_11.json")
        for n in data["notes"]:
            n["fret"] += (pc - 10) % 12
            n["position"] += (pc - 10) % 12
        names = note_row(rp.render_svg(data, key, key))
        assert len(names) == len(data["notes"]), key
        assert set(names) <= set(spelling.split()), key
        assert not any(ch.isdigit() for name in names for ch in name), key


def test_duplicate_positions_collapse_to_single_neck_digit():
    data = load("e_c11_openstring_19.json")
    svg = svg_for("e_c11_openstring_19.json", "e")
    # string3 fret12 と fret9 はそれぞれ2回ずつ弾くが、指板図には1つずつしか現れない。
    for fret in (12, 9):
        matches = [t for x, y, t in texts(svg) if t == str(fret) and abs(y - (
            rp.NECK_STRING_TOP + (3 - 1) * rp.NECK_ROW_H + 7)) < 0.5]
        assert len(matches) == 1, (fret, matches)


def test_compact_tab():
    svg = svg_for("bb_c11_11.json", "bb")
    labels = [t for _, _, t in texts(svg)]
    assert rp.ROOTS["bb"]["label"] in labels
    assert not set(labels).intersection({"運指", "位置", "人", "薬/小", "開放"})
    assert not any("c11" in t or t.endswith(" 音") for t in labels)
    assert not any(STRING_ROW_Y[6] + 12 < y < rp.NECK_TOP - 10 for _, y, _ in texts(svg))
    assert rp.NECK_TOP - STRING_ROW_Y[6] <= 90


def test_invalid_inputs_are_rejected(tmp_path):
    cases = {
        "version": {"version": 2, "config": "c11", "length": 1, "notes": []},
        "finger": {"version": 3, "config": "c11", "length": 1, "notes": [
            {"string": 1, "fret": 6, "finger": "index", "position": 7}]},
        "string_set": {"version": 3, "config": "c11", "length": 1, "notes": [
            {"string": 1, "fret": 6, "finger": "index", "position": 6}]},
    }
    for name, data in cases.items():
        path = tmp_path / f"{name}.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        result = subprocess.run(
            [sys.executable, str(ROOT / "tools" / "render_phrase.py"), str(path),
             "--out-dir", str(tmp_path / "out")],
            capture_output=True, text=True, check=False,
        )
        assert result.returncode != 0, (name, result)
        assert result.stderr
        assert not (tmp_path / "out" / f"{name}.svg").exists()


def test_cli_single_file_and_directory(tmp_path):
    out_dir = tmp_path / "out"
    result = subprocess.run(
        [sys.executable, str(ROOT / "tools" / "render_phrase.py"),
         str(FIXTURES / "bb_c11_11.json"), "--out-dir", str(out_dir)],
        capture_output=True, text=True, check=False,
    )
    assert result.returncode == 0, result
    assert (out_dir / "bb_c11_11.svg").exists()

    out_dir2 = tmp_path / "out_dir_mode"
    result = subprocess.run(
        [sys.executable, str(ROOT / "tools" / "render_phrase.py"),
         str(FIXTURES), "--root", "bb", "--out-dir", str(out_dir2)],
        capture_output=True, text=True, check=False,
    )
    # e_c11_openstring_19.json は bb ルートでは先頭・末尾がルートと一致せず失敗する。
    assert result.returncode != 0, result


def main():
    failures = 0
    for name, fn in sorted(globals().items()):
        if name.startswith("test_") and callable(fn):
            import inspect
            if "tmp_path" in inspect.signature(fn).parameters:
                import tempfile
                with tempfile.TemporaryDirectory() as d:
                    fn(Path(d))
            else:
                fn()
            print(name, "ok")
    if failures:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
