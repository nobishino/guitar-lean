"""Run after lake build guitar-json, from the repository root.

各CLI呼び出しの所要時間を標準エラーに1行ずつ記録し、最後に遅い順の上位と
全体の実時間を要約する。JSON（標準出力）の検査結果には混ぜない。
"""
import argparse
import json
import subprocess
import sys
import time
from pathlib import Path


KEYS = "c cs d eb e f fs g gs a bb b".split()
TIMINGS = []  # (経過秒, 呼び出しの説明)


def log(message):
    # バッファリングで時刻がまとめて出ないよう、1行ごとに flush する。
    print(message, file=sys.stderr, flush=True)


def describe(config, length, args):
    """キー・config・音数・モードを、既定値かどうかも区別して表す。"""
    if "--root" in args:
        key = args[args.index("--root") + 1]
    else:
        key = "bb(既定)"
    if "--example" in args:
        mode = "example"
    elif "--shift-only" in args:
        mode = "shift-only"
    else:
        mode = "通常最適化(既定)"
    extra = []
    rest = iter(args)
    for a in rest:
        if a == "--root":
            next(rest, None)
        elif a not in ("--example", "--shift-only"):
            extra.append(a)
    text = f"key={key} config={config} length={length} mode={mode}"
    return text + (f" args={' '.join(extra)}" if extra else "")


def run(config, length, expected, *args):
    target = describe(config, length, args)
    start = time.monotonic()
    result = subprocess.run(
        [".lake/build/bin/guitar-json", config, str(length), *args],
        capture_output=True, text=True, check=False,
    )
    elapsed = time.monotonic() - start
    TIMINGS.append((elapsed, target))
    log(f"[time] {target} exit={result.returncode} expected={expected} elapsed={elapsed:.2f}s")
    assert result.returncode == expected, (target, result)
    if expected:
        assert not result.stdout and result.stderr, (target, result)
        return
    data = json.loads(result.stdout)
    root = args[args.index("--root") + 1] if "--root" in args else "bb"
    validate(data, config, length, KEYS.index(root))
    return data


def summarize(wall, top=10):
    total = sum(t for t, _ in TIMINGS)
    log(f"[time] 要約: CLI呼び出し {len(TIMINGS)} 件、CLI時間の合計 {total:.2f}s、全体の実時間 {wall:.2f}s")
    log(f"[time] 遅い順の上位 {min(top, len(TIMINGS))} 件:")
    for elapsed, target in sorted(TIMINGS, reverse=True)[:top]:
        log(f"[time]   {elapsed:8.2f}s  {target}")
    example = [t for t, d in TIMINGS if "mode=example" in d]
    if example:
        log(f"[time] --example 全{len(example)}件の合計 {sum(example):.2f}s")


def validate(data, config, length, pc=10):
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
        if n["finger"] == "openString":
            assert n["fret"] == 0 and n["position"] == 1
            continue
        assert n["fret"] - n["position"] in {"index": (0,), "pinky": (2, 3)}[n["finger"]]
    pitches = [[0, 64, 59, 55, 50, 45, 40][n["string"]] + n["fret"] for n in notes]
    assert pitches[0] % 12 == pitches[-1] % 12 == pc
    assert all((x - pc) % 12 in (0, 3, 5, 7, 10) for x in pitches)
    assert all(abs(a - b) in (2, 3) for a, b in zip(pitches, pitches[1:]))
    for a, b in zip(notes, notes[1:]):
        fingers = (a["finger"], b["finger"])
        if "openString" in fingers:
            continue
        if fingers == ("pinky", "index"):
            assert a["fret"] - b["fret"] in (2, 3)
        elif fingers == ("index", "pinky"):
            assert a["position"] == b["position"]
        else:
            assert fingers == ("index", "index") and a["string"] == b["string"]
    print(config, length, "validated")


def check_placement(data, pc):
    """開放音と構成音から独立にBOXを復元し、3弦をまとめて最低位置に置く。"""
    box, first = map(int, data["config"][1:])
    tuning = [0, 64, 59, 55, 50, 45, 40]
    shape = {}
    for string in range(first, first + 3):
        frets = [f for f in range(6, 30) if (tuning[string] + f - 10) % 12 in (0, 3, 5, 7, 10)]
        shape[string] = frets[box - 1:box + 3]
    base = min(fs[0] for fs in shape.values())
    shift = (base + pc - 10) % 12 - base
    played = {(n["string"], n["fret"]) for n in data["notes"]}
    assert played <= {(s, f + shift) for s, fs in shape.items() for f in fs}
    for edge in (0, -1):
        assert any((s, fs[edge] + shift) in played for s, fs in shape.items())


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
    start = time.monotonic()
    try:
        run_cli_tests()
    finally:
        # 失敗したときも、それまでの計測結果を残す。
        summarize(time.monotonic() - start)


def run_cli_tests():
    run("c11", 13, 2, "--root", "unknown")
    run("c11", 11, 2, "--example")
    run("c11", 13, 2, "--example", "--shift-only")
    run("c11", 1, 1, "--root", "e")
    # 具体例の参照だけでなく、開放弦を含む通常の最適化を最後まで実行する。
    e = run("c11", 13, 0, "--root", "e")
    check_placement(e, 4)
    assert any(n["finger"] == "openString" for n in e["notes"])
    run("c11", 11, 0, "--root", "b")
    assert run("c11", 11, 0, "--root", "bb") == run("c11", 11, 0)
    for root in KEYS:
        for box in range(1, 6):
            for string in range(1, 5):
                data = run(f"c{box}{string}", 13, 0, "--root", root, "--example")
                check_placement(data, KEYS.index(root))
    # 両CLI方式の演奏情報と公開スキーマを検査する。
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
