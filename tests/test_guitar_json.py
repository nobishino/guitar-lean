"""Run after lake build guitar-json, from the repository root."""
import json
import subprocess


def run(config, length, expected):
    result = subprocess.run(
        [".lake/build/bin/guitar-json", config, str(length)],
        capture_output=True, text=True, check=False,
    )
    assert result.returncode == expected, result
    if expected:
        assert not result.stdout and result.stderr, result
        return
    data = json.loads(result.stdout)
    assert data["version"] == 1 and data["config"] == config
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
    assert cost + moves ** 2 == data["cost"]


run("c11", 11, 0)
run("c11", 1, 1)
run("c61", 11, 2)
run("c11", 0, 2)
