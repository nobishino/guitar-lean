"""公開前に、譜面の欠落や別キーの取り違えを検出する。"""
import argparse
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
keys = ["bb"] if args.bb_only else ROOTS
for key in keys:
    for box in range(1, 6):
        for string in range(1, 5):
            path = args.site / "scores" / key / f"c{box}{string}.svg"
            svg = ElementTree.parse(path).getroot()
            assert svg.tag == "{http://www.w3.org/2000/svg}svg", path
            assert ROOTS[key]["label"] in [el.text for el in svg.findall("{*}text")], path
print(f"{len(keys) * 20} SVGs checked")
