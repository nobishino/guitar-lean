"""tools/render_phrase.py の出力テスト。

docs/guitar-json.md の「AIに渡す描画指示」の通り、SVG に埋め込んだ data 属性
ではなく、実際に描画された文字とその座標から string/fret/finger/position を
復元し、元の JSON v3 の notes と順序を含めて照合する。
"""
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
RECT_RE = re.compile(r'<rect x="([-0-9.]+)" y="([-0-9.]+)" width="([-0-9.]+)" height="([-0-9.]+)"[^>]*fill="([^"]+)"')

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
    """TAB 部分の実テキストと座標から (string, fret, finger, position) を列ごとに復元する。"""
    finger_by_label = {v: k for k, v in rp.FINGER_LABELS.items()}

    fret_cells = []  # (x, string, fret)
    for x, y, t in texts(svg):
        for s, row_y in STRING_ROW_Y.items():
            if abs(y - (row_y + 10)) < 0.5 and t.lstrip("-").isdigit():
                fret_cells.append((x, s, int(t)))
    fret_cells.sort(key=lambda e: e[0])

    finger_cells = {}
    position_cells = {}
    for x, y, t in texts(svg):
        if abs(y - (rp.FINGER_ROW_Y + 2)) < 0.5 and t in finger_by_label:
            finger_cells[round(x, 1)] = finger_by_label[t]
        if abs(y - (rp.POSITION_ROW_Y + 1)) < 0.5 and t.isdigit():
            position_cells[round(x, 1)] = int(t)

    finger_xs = sorted(finger_cells)
    position_xs = sorted(position_cells)
    assert len(finger_xs) == len(fret_cells) == len(position_xs), (len(finger_xs), len(fret_cells), len(position_xs))

    notes = []
    for (x, string, fret), fx, px in zip(fret_cells, finger_xs, position_xs):
        notes.append({
            "string": string,
            "fret": fret,
            "finger": finger_cells[fx],
            "position": position_cells[px],
        })
    return notes


def test_tab_round_trip_bb():
    data = load("bb_c11_11.json")
    svg = rp.render_svg(data, "bb", "bb_c11_11.json")
    recovered = recover_tab_notes(svg)
    assert recovered == data["notes"]


def test_tab_round_trip_e_open_string():
    data = load("e_c11_openstring_19.json")
    svg = rp.render_svg(data, "e", "e_c11_openstring_19.json")
    recovered = recover_tab_notes(svg)
    assert recovered == data["notes"]


def test_tab_root_circles_match_pitch_class():
    for name, root in (("bb_c11_11.json", "bb"), ("e_c11_openstring_19.json", "e")):
        data = load(name)
        svg = svg_for(name, root)
        root_pc = rp.ROOTS[root]["pc"]
        tab_root_circles = [c for c in circles(svg) if abs(c[2] - 22) < 0.1]
        expected = sum(1 for n in data["notes"] if (rp.TUNING[n["string"]] + n["fret"]) % 12 == root_pc)
        assert len(tab_root_circles) == expected, name


def test_neck_covers_all_scale_tones_and_extends_beyond_15f():
    data = load("e_c11_openstring_19.json")
    svg = svg_for("e_c11_openstring_19.json", "e")
    root = "e"
    scale_pcs = set(rp.ROOTS[root]["names"])
    fret_max = max(rp.MIN_FRET_MAX, max(n["fret"] for n in data["notes"]))
    assert fret_max > 15  # このフィクスチャは15F超を含む

    played = {(n["string"], n["fret"]) for n in data["notes"]}
    neck_dot_r6 = [(round(float(cx)), round(float(cy))) for cx, cy in
                   re.findall(r'<circle cx="([-0-9.]+)" cy="([-0-9.]+)" r="6" fill="[^"]+"/>', svg)]
    all_texts = texts(svg)

    # 指板図の弦ごとの y 座標は render_neck と同じ式 (NECK_TOP を top として渡した場合) になる。
    string_top = rp.NECK_STRING_TOP
    for s in range(1, 7):
        y = string_top + (s - 1) * rp.NECK_ROW_H
        for f in range(0, fret_max + 1):
            pitch = rp.TUNING[s] + f
            pc = pitch % 12
            if pc not in scale_pcs:
                continue
            if (s, f) in played:
                # 使用した位置は数字に置換され、点は出ない。
                found = [t for (x, ty, t) in all_texts if abs(ty - (y + 7)) < 0.5 and t == str(f)]
                assert found, (s, f)
            else:
                found_dot = any(abs(cy - y) < 0.5 for cx, cy in neck_dot_r6)
                assert found_dot, (s, f)


def test_duplicate_positions_collapse_to_single_neck_digit():
    data = load("e_c11_openstring_19.json")
    svg = svg_for("e_c11_openstring_19.json", "e")
    # string3 fret12 と fret9 はそれぞれ2回ずつ弾くが、指板図には1つずつしか現れない。
    for fret in (12, 9):
        matches = [t for x, y, t in texts(svg) if t == str(fret) and abs(y - (
            rp.NECK_STRING_TOP + (3 - 1) * rp.NECK_ROW_H + 7)) < 0.5]
        assert len(matches) == 1, (fret, matches)


def test_position_change_highlighted():
    data = load("bb_c11_11.json")
    svg = svg_for("bb_c11_11.json", "bb")
    rects = [(float(x), float(y), w, h, fill) for x, y, w, h, fill in RECT_RE.findall(svg)]
    hand_rects = [r for r in rects if abs(float(r[2]) - rp.HAND_BOX_W) < 0.1]
    hand_rects.sort(key=lambda r: r[0])
    # 2列ずつ(運指, 位置)が同じ背景色を持つ。
    positions = [n["position"] for n in data["notes"]]
    expected_changed = [i == 0 or positions[i] != positions[i - 1] for i in range(len(positions))]
    fills_by_col = [hand_rects[2 * i][4] for i in range(len(positions))]
    for changed, fill in zip(expected_changed, fills_by_col):
        if changed:
            assert fill == rp.GREEN_DARK
        else:
            assert fill == rp.GREEN_LIGHT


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
