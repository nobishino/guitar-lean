#!/usr/bin/env python3
"""ビルド済みの guitar-json で、BOX 5通り × 使用弦4通りの20件を生成する。

各 config を通常最適化（guitar-json <config> <音数>）で生成し、
<出力先>/<config>.json に書き込む。config ごとの所要時間と終了コードは
標準エラーに1行ずつ記録し、JSON には混ぜない。最後に遅い順の上位と、
処理時間の合計・20件全体の実時間を要約する。

1件でも失敗したら、その config をログに残して非ゼロで終了する。
書き込みは一時ファイル経由で行い、成功した config だけが <config>.json になる。
"""
from __future__ import annotations

import argparse
import subprocess
import sys
import time
from pathlib import Path

CONFIGS = [f"c{box}{string}" for box in range(1, 6) for string in range(1, 5)]


def log(message: str) -> None:
    print(message, file=sys.stderr, flush=True)


def generate(binary: str, config: str, length: int, out_dir: Path, root: str | None):
    """1件を生成し、(config, 終了コード, 経過秒) を返す。"""
    args = [binary, config, str(length)] + (["--root", root] if root else [])
    tmp = out_dir / f".{config}.json.tmp"
    start = time.monotonic()
    with tmp.open("wb") as out:
        code = subprocess.run(args, stdout=out, check=False).returncode
    elapsed = time.monotonic() - start
    if code == 0:
        tmp.replace(out_dir / f"{config}.json")
    else:
        tmp.unlink(missing_ok=True)
    log(f"[time] key={root or 'bb(既定)'} config={config} length={length} "
        f"exit={code} elapsed={elapsed:.2f}s")
    return config, code, elapsed


def summarize(results, wall: float, top: int = 5) -> None:
    total = sum(e for _, _, e in results)
    log(f"[time] 要約: 生成 {len(results)} 件、処理時間の合計 {total:.2f}s、全体の実時間 {wall:.2f}s")
    log(f"[time] 遅い順の上位 {min(top, len(results))} 件:")
    for config, code, elapsed in sorted(results, key=lambda r: -r[2])[:top]:
        log(f"[time]   {elapsed:8.2f}s  {config} exit={code}")


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--length", type=int, default=13)
    parser.add_argument("--root", default=None, help="キー（省略時は guitar-json の既定 bb）")
    parser.add_argument("--binary", default=".lake/build/bin/guitar-json")
    args = parser.parse_args(argv)
    args.out_dir.mkdir(parents=True, exist_ok=True)

    start = time.monotonic()
    results = [generate(args.binary, c, args.length, args.out_dir, args.root) for c in CONFIGS]
    summarize(results, time.monotonic() - start)
    failed = [c for c, code, _ in results if code != 0]
    if failed:
        log(f"::error::生成に失敗した config: {' '.join(failed)}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
