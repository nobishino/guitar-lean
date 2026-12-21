"""公開前に、譜面の欠落や別キーの取り違えを検出する。"""
import argparse
import struct
import sys
from pathlib import Path
from xml.etree import ElementTree

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from render_phrase import ROOTS

parser = argparse.ArgumentParser()
parser.add_argument("site", type=Path)
parser.add_argument("--bb-only", action="store_true")
args = parser.parse_args()
for name in ("index.html", "viewer.js", "guitar-phrases-tab.pdf"):
    assert (args.site / name).stat().st_size > 0, name

# 共有カードとファビコン: 画像が含まれ、公開HTMLから静的に参照されていること。
PAGES_URL = "https://nobishino.github.io/guitar-lean/"
html = (args.site / "index.html").read_text(encoding="utf-8")
assert "<title>Pentatonic Phrases</title>" in html
for name, size in (("assets/og-image.png", (1200, 630)), ("assets/favicon-32.png", (32, 32))):
    data = (args.site / name).read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", name
    assert struct.unpack(">II", data[16:24]) == size, name
assert ElementTree.parse(args.site / "assets/favicon.svg").getroot().tag.endswith("svg")
for tag in (
    '<meta property="og:title" content="Pentatonic Phrases">',
    '<meta property="og:type" content="website">',
    f'<meta property="og:url" content="{PAGES_URL}">',
    f'<meta property="og:image" content="{PAGES_URL}assets/og-image.png">',
    '<meta property="og:image:width" content="1200">',
    '<meta property="og:image:height" content="630">',
    '<meta name="twitter:card" content="summary_large_image">',
    '<link rel="icon" href="assets/favicon.svg" type="image/svg+xml">',
    '<link rel="icon" href="assets/favicon-32.png" type="image/png" sizes="32x32">',
):
    assert tag in html, tag
assert '<meta property="og:image:alt" content="' in html
keys = ["bb"] if args.bb_only else ROOTS
for key in keys:
    for box in range(1, 6):
        for string in range(1, 5):
            path = args.site / "scores" / key / f"c{box}{string}.svg"
            svg = ElementTree.parse(path).getroot()
            assert svg.tag == "{http://www.w3.org/2000/svg}svg", path
            assert ROOTS[key]["label"] in [el.text for el in svg.findall("{*}text")], path
print(f"{len(keys) * 20} SVGs checked")
