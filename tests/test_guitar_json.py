"""Run after lake build guitar-json, from the repository root."""
import json
import subprocess


def independent_shift_cost(notes):
    cost = moves = 0
    for a, b in zip(notes, notes[1:]):
        cross = a["string"] != b["string"]
        fingers = (a["finger"], b["finger"])
        stretch = fingers == ("pinky", "index")
        if stretch:
            assert a["fret"] - b["fret"] in (2, 3)
        elif fingers == ("index", "pinky"):
            assert a["position"] == b["position"]
        else:
            assert fingers == ("index", "index") and not cross
        charged = a["position"] != b["position"] and not stretch
        if cross:
            cost += moves ** 2 + int(charged)
            moves = 0
        elif charged:
            moves += 1
    return cost + moves ** 2


def note(string, fret, finger, position):
    return dict(string=string, fret=fret, finger=finger, position=position)


# 小指を固定したまま人差し指の位置を1F変える。両方向・両弦条件。
for string in (2, 3):
    assert independent_shift_cost([
        note(2, 13, "pinky", 11), note(string, 10, "index", 10)
    ]) == 0
    assert independent_shift_cost([
        note(2, 13, "pinky", 10), note(string, 11, "index", 11)
    ]) == 0

# 伸縮は同一弦の移動回数を増やさず、弦移動は区間を区切る。
assert independent_shift_cost([
    note(2, 9, "index", 9), note(2, 11, "index", 11),
    note(2, 13, "pinky", 11), note(2, 10, "index", 10),
    note(2, 8, "index", 8),
]) == 4
assert independent_shift_cost([
    note(2, 9, "index", 9), note(2, 11, "index", 11),
    note(2, 13, "pinky", 11), note(3, 10, "index", 10),
    note(3, 8, "index", 8),
]) == 2


def run(config, length, expected, *args):
    result = subprocess.run(
        [".lake/build/bin/guitar-json", config, str(length), *args],
        capture_output=True, text=True, check=False,
    )
    assert result.returncode == expected, result
    if expected:
        assert not result.stdout and result.stderr, result
        return
    data = json.loads(result.stdout)
    assert data["version"] == 2 and data["config"] == config
    notes = data["notes"]
    assert data["length"] == len(notes) == length
    assert {n["string"] for n in notes} == {1, 2, 3}
    for n in notes:
        assert n["position"] > 0
        assert n["fret"] - n["position"] in {"index": (0,), "pinky": (2, 3)}[n["finger"]]
    pitches = [[0, 64, 59, 55][n["string"]] + n["fret"] for n in notes]
    assert pitches[0] % 12 == pitches[-1] % 12 == 10
    assert all(abs(a - b) in (2, 3) for a, b in zip(pitches, pitches[1:]))
    shift = independent_shift_cost(notes)
    positions = [(n["string"], n["fret"]) for n in notes]
    # 出現位置の全組を独立に集計する。隣り合う出現だけに限定しない。
    repeats = sum(
        3 if j - i <= 2 else 2 if j - i <= 4 else 1
        for i, loc in enumerate(positions)
        for j in range(i + 1, length) if positions[j] == loc
    )
    assert data["mode"] == ("shift-only" if args else "combined")
    assert data["shiftCost"] == shift and data["repetitionCost"] == repeats
    assert data["cost"] == (shift if args else shift + repeats)
    print(config, length, data["mode"], shift, repeats, len(set(positions)))
    return shift, repeats, len(set(positions))


# 最適解の具体的なコストはモデル変更で変わるため、独立採点との一致を検査する。
run("c11", 11, 0)
run("c11", 13, 0, "--shift-only")
run("c11", 13, 0)
run("c11", 15, 0, "--shift-only")
run("c11", 15, 0)
run("c11", 11, 2, "--unknown")
run("c11", 1, 1, "--shift-only")
run("c11", 1, 1)
run("c61", 11, 2)
run("c11", 0, 2)
