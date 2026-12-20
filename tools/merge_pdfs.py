#!/usr/bin/env python3
"""render_phrase.py が出力した単ページPDFを、ファイル名順に1つのPDFへ結合する。

使い方::

    python3 tools/merge_pdfs.py --out guitar-phrases-tab.pdf out/*.pdf
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

from pypdf import PdfWriter


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pdfs", nargs="+", type=Path, help="結合するPDF (ファイル名順)")
    parser.add_argument("--out", type=Path, required=True, help="出力先PDF")
    args = parser.parse_args(argv)

    pdfs = sorted(args.pdfs, key=lambda p: p.name)
    if not pdfs:
        print("結合するPDFがありません", file=sys.stderr)
        return 1

    writer = PdfWriter()
    for pdf in pdfs:
        writer.append(str(pdf))
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with open(args.out, "wb") as f:
        writer.write(f)
    print(f"{len(pdfs)} 件を {args.out} に結合しました")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
