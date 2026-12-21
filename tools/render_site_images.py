#!/usr/bin/env python3
"""GitHub Pages 用の共有画像（OGP）とファビコンの PNG を SVG から書き出す。

web/assets/og-image.svg（承認済みの文字なし指板図）→ og-image.png（1200×630）
web/assets/favicon.svg（紺の角丸にミントのリングと中心点）→ favicon-32.png（32×32）

PNG はコミットしておき、SVG を変えたときだけこのスクリプトで作り直す。
cairosvg の版は tools/requirements.txt で固定している。
"""
from pathlib import Path

import cairosvg

ASSETS = Path(__file__).resolve().parents[1] / "web" / "assets"


def main() -> None:
    cairosvg.svg2png(url=str(ASSETS / "og-image.svg"), write_to=str(ASSETS / "og-image.png"),
                     output_width=1200, output_height=630)
    cairosvg.svg2png(url=str(ASSETS / "favicon.svg"), write_to=str(ASSETS / "favicon-32.png"),
                     output_width=32, output_height=32)
    for name in ("og-image.png", "favicon-32.png"):
        print(ASSETS / name)


if __name__ == "__main__":
    main()
