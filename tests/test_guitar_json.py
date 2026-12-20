"""Run after lake build guitar-json, from the repository root."""
import json
import subprocess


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
    cost = moves = 0
    for a, b in zip(notes, notes[1:]):
        if a["string"] != b["string"]:
            assert a["position"] == b["position"]
            cost += moves ** 2
            moves = 0
        elif a["position"] != b["position"]:
            moves += 1
    shift = cost + moves ** 2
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


# 2弦11Fは指や手の位置が変わっても同じ場所。1弦6Fは同音高だが別の場所。
assert run("c11", 11, 0) == (2, 17, 7)
assert run("c11", 13, 0, "--shift-only") == (2, 25, 7)
assert run("c11", 13, 0) == (2, 9, 9)
assert run("c11", 15, 0, "--shift-only") == (2, 36, 7)
assert run("c11", 15, 0) == (2, 10, 10)
run("c11", 11, 2, "--unknown")
run("c11", 1, 1, "--shift-only")
run("c11", 1, 1)
run("c61", 11, 2)
run("c11", 0, 2)
