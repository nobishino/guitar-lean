#!/usr/bin/env python3
"""ブログ記事（docs/blog/article.md）を GitHub Pages 用の1枚の HTML にする。

    pip install markdown==3.7
    python3 tools/render_blog.py public/blog

出力先に index.html を書き、記事が参照する images/ の画像をコピーする。
記事中の相対リンクが指す画像がなければ、エラーで止まる。
"""
from __future__ import annotations

import html
import re
import shutil
import sys
from pathlib import Path

import markdown

ROOT = Path(__file__).resolve().parent.parent
ARTICLE = ROOT / "docs" / "blog" / "article.md"

CSS = """
:root{--ink:#162945;--muted:#5d6f7e;--green:#00796e;--line:#d8e1e6}
body{margin:0;color:var(--ink);background:#f3f7f7;font:17px/1.85 system-ui,"Noto Sans JP",sans-serif}
header{background:var(--ink);color:#fff;padding:10px 20px;font-size:14px}
header a{color:#65f1c4;text-decoration:none}
main{max-width:820px;margin:0 auto;padding:28px 22px 80px;background:#fff;min-height:100vh;box-sizing:border-box}
h1{font-size:28px;line-height:1.4;margin:.4em 0 1em}
h2{font-size:22px;margin:2.2em 0 .6em;padding-bottom:.25em;border-bottom:2px solid var(--line)}
h3{font-size:18px;margin:1.8em 0 .5em}
a{color:var(--green)}
img{max-width:100%;height:auto;display:block;margin:1.2em auto}
pre{background:#f6f8fa;border:1px solid var(--line);border-radius:8px;padding:14px 16px;overflow-x:auto;
    font-size:14px;line-height:1.55}
code{font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;font-size:.88em}
:not(pre)>code{background:#eef3f5;border-radius:4px;padding:.1em .35em}
table{border-collapse:collapse;width:100%;font-size:15px;line-height:1.6;margin:1.2em 0;display:block;overflow-x:auto}
th,td{border:1px solid var(--line);padding:6px 10px;vertical-align:top;text-align:left}
th{background:#f3f7f7}
blockquote{margin:1em 0;padding:0 1em;color:var(--muted);border-left:4px solid var(--line)}
"""


def render(out_dir: Path) -> None:
    text = ARTICLE.read_text(encoding="utf-8")
    title_match = re.search(r"^# (.+)$", text, re.M)
    title = title_match.group(1).strip() if title_match else "guitar-lean"
    body = markdown.markdown(text, extensions=["tables", "fenced_code"], output_format="html")

    out_dir.mkdir(parents=True, exist_ok=True)
    images = sorted(set(re.findall(r'src="(images/[^"]+)"', body)))
    for rel in images:
        src = ARTICLE.parent / rel
        if not src.is_file():
            sys.exit(f"記事が参照する画像がありません: {rel}")
        dst = out_dir / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dst)

    page = f"""<!DOCTYPE html>
<html lang="ja">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title)}</title>
<meta property="og:title" content="{html.escape(title)}">
<meta property="og:type" content="article">
<link rel="icon" href="../assets/favicon.svg" type="image/svg+xml">
<style>{CSS}</style>
</head>
<body>
<header><a href="../">Pentatonic Phrases</a> / ブログ</header>
<main>
{body}
</main>
</body>
</html>
"""
    (out_dir / "index.html").write_text(page, encoding="utf-8")
    print(f"{out_dir / 'index.html'}（画像 {len(images)} 枚）")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("使い方: python3 tools/render_blog.py <出力先ディレクトリ>")
    render(Path(sys.argv[1]))
