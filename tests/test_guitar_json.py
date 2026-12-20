"""Run after lake build guitar-json, from the repository root."""
import argparse
import json
import subprocess
from pathlib import Path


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
    return validate(data, config, length)


def validate(data, config, length):
    assert set(data) == {"version", "config", "length", "notes"}, config
    assert type(data["version"]) is int and data["version"] == 3
    assert data["config"] == config
    assert type(data["length"]) is int and isinstance(data["notes"], list)
    notes = data["notes"]
    assert data["length"] == len(notes) == length
    first = int(config[2])
    assert {n["string"] for n in notes} == set(range(first, first + 3))
    for n in notes:
        assert set(n) == {"string", "fret", "finger", "position"}
        assert all(type(n[k]) is int for k in ("string", "fret", "position"))
        assert n["fret"] >= 0 and n["position"] > 0
        assert n["fret"] - n["position"] in {"index": (0,), "pinky": (2, 3)}[n["finger"]]
    pitches = [[0, 64, 59, 55, 50, 45, 40][n["string"]] + n["fret"] for n in notes]
    assert pitches[0] % 12 == pitches[-1] % 12 == 10
    assert all(abs(a - b) in (2, 3) for a, b in zip(pitches, pitches[1:]))
    for a, b in zip(notes, notes[1:]):
        fingers = (a["finger"], b["finger"])
        if fingers == ("pinky", "index"):
            assert a["fret"] - b["fret"] in (2, 3)
        elif fingers == ("index", "pinky"):
            assert a["position"] == b["position"]
        else:
            assert fingers == ("index", "index") and a["string"] == b["string"]
    print(config, length, "validated")


def validate_directory(directory):
    configs = {f"c{box}{string}" for box in range(1, 6) for string in range(1, 5)}
    files = {p.stem: p for p in directory.glob("*.json")}
    assert files.keys() == configs, (configs - files.keys(), files.keys() - configs)
    for config, path in sorted(files.items()):
        validate(json.loads(path.read_text(encoding="utf-8")), config, 13)
    print("Validated all 20 generated JSON files")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--directory", type=Path)
    args = parser.parse_args()
    if args.directory is not None:
        validate_directory(args.directory)
        return
    # 両CLI方式の演奏情報と公開スキーマを検査する。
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


if __name__ == "__main__":
    main()
