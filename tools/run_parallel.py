#!/usr/bin/env python3
"""複数のシェルコマンドを同時に実行し、それぞれの終了コードを個別に回収する。

使い方::

    python3 tools/run_parallel.py \\
        --task json-test 'python3 tests/test_guitar_json.py' \\
        --task generate 'python3 tools/generate_phrases.py --out-dir generated-json'

- 各タスクの標準出力・標準エラーは1行ずつ「[タスク名] 」を付けて出す。
- 一方が失敗しても他方は最後まで実行し、両方の結果を報告する。
  1つでも失敗すれば非ゼロで終了する。
- タスクはそれぞれ別のプロセスグループで起動する。このスクリプトが
  SIGTERM/SIGINT を受けたときや例外で終わるときは、グループごと終了させ、
  子プロセス（孫プロセスを含む）を残さない。
"""
from __future__ import annotations

import argparse
import os
import signal
import subprocess
import sys
import threading
import time


def log(message: str) -> None:
    print(message, flush=True)


def watch(name: str, proc: subprocess.Popen, began: float, results: dict) -> None:
    """出力に名前を付けて転送し、終了した時点の経過秒を記録する。"""
    for line in proc.stdout:
        sys.stdout.write(f"[{name}] {line}")
        sys.stdout.flush()
    code = proc.wait()
    results[name] = (code, time.monotonic() - began)


def kill_group(proc: subprocess.Popen) -> None:
    # リーダーが終わっていても、同じグループに残った孫プロセスを終了させる。
    try:
        os.killpg(proc.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--task", nargs=2, action="append", required=True,
                        metavar=("NAME", "COMMAND"))
    args = parser.parse_args(argv)

    env = dict(os.environ, PYTHONUNBUFFERED="1")
    procs = []
    results = {}

    def on_signal(signum, _frame):
        for p in procs:
            kill_group(p)
        raise SystemExit(128 + signum)

    signal.signal(signal.SIGTERM, on_signal)
    signal.signal(signal.SIGINT, on_signal)

    names = [name for name, _ in args.task]
    if len(set(names)) != len(names):
        parser.error("タスク名が重複しています")
    start = time.monotonic()
    watchers = []
    try:
        for name, command in args.task:
            log(f"[{name}] 開始: {command}")
            proc = subprocess.Popen(
                ["bash", "-o", "pipefail", "-c", command], stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT, text=True, bufsize=1, env=env,
                start_new_session=True,
            )
            procs.append(proc)
            watcher = threading.Thread(target=watch, args=(name, proc, time.monotonic(), results),
                                       daemon=True)
            watcher.start()
            watchers.append(watcher)
        for watcher in watchers:
            watcher.join()
    finally:
        for p in procs:
            kill_group(p)

    wall = time.monotonic() - start
    for name in names:
        code, elapsed = results[name]
        state = "成功" if code == 0 else "失敗"
        log(f"[time] {name}: {state} exit={code} elapsed={elapsed:.2f}s")
        if code != 0:
            log(f"::error::{name} が終了コード {code} で失敗しました")
    log(f"[time] 並行実行の全体の実時間 {wall:.2f}s")
    return 0 if all(code == 0 for code, _ in results.values()) else 1


if __name__ == "__main__":
    raise SystemExit(main())
