"""実ブラウザで操作と譜面の切り替えを検査する。引数はサイトのルート。"""
import shutil
import sys
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from threading import Thread

from playwright.sync_api import sync_playwright


class Handler(SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


server = ThreadingHTTPServer(("127.0.0.1", 0), partial(Handler, directory=sys.argv[1]))
Thread(target=server.serve_forever, daemon=True).start()
url = f"http://127.0.0.1:{server.server_port}/"
with sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path=shutil.which("google-chrome"))
    page = browser.new_page(viewport=dict(width=1360, height=860))
    errors = []
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.goto(url)

    def check(root="bb", box=1, first=1, link=True):
        if link:
            page.wait_for_url(f"**/#{root}/c{box}{first}", timeout=3000)
        assert page.locator("img").get_attribute("src") == f"scores/{root}/c{box}{first}.svg"
        page.wait_for_function("document.images[0].complete && document.images[0].naturalWidth"
                               " && !document.images[0].hidden", timeout=5000)

    def panel_shown():
        return page.locator("#controls").is_visible()

    def set_panel(on):
        if page.locator("#toggle").is_checked() != on:
            page.locator(".toggle").click()
        assert panel_shown() == on

    def assert_initial_view():
        # ヘッダーと右下の識別子は存在せず、操作パネルはOFFで始まる。
        assert page.locator("header, #config").count() == 0
        assert "/ c" not in page.locator("body").inner_text()
        assert not page.locator("#toggle").is_checked() and not panel_shown()

    def assert_no_overlap():
        boxes = [page.locator(sel).bounding_box() for sel in ("figure", "footer", "#controls")
                 if page.locator(sel).is_visible()]
        for upper, lower in zip(boxes, boxes[1:]):
            assert upper["y"] + upper["height"] <= lower["y"] + 0.5, (upper, lower)
        assert page.locator(".toggle").is_visible()
        assert page.evaluate("document.documentElement.scrollWidth<=innerWidth && "
                             "document.documentElement.scrollHeight<=innerHeight")

    check()
    assert_initial_view()
    page.screenshot(path="desktop.png")
    # トグルは譜面とURLを変えない。OFFでは操作ボタンにフォーカスが入らない。
    figure_off = page.locator("figure").bounding_box()["height"]
    page.locator("#toggle").focus()
    page.keyboard.press("Space")
    assert panel_shown()
    assert page.locator("#key").inner_text() == "B♭"
    assert page.locator("#box").inner_text() == "1 · 2 · 3"
    assert page.locator("#strings").inner_text() == "1–3弦"
    assert page.locator("figure").bounding_box()["height"] < figure_off
    page.screenshot(path="viewport-1360-on.png")
    page.keyboard.press("Space")
    assert not panel_shown()
    assert page.locator("figure").bounding_box()["height"] == figure_off
    assert page.url.endswith("#bb/c11")
    page.keyboard.press("Tab")
    assert page.evaluate("!document.activeElement.closest('#controls')")
    page.locator("#controls button").first.focus()
    assert page.evaluate("!document.activeElement.closest('#controls')")
    page.locator("body").click(position=dict(x=5, y=5))
    check()
    for key in ["w", "ArrowUp", "Control+a"]:
        page.keyboard.press(key)
        check()
    for key in ["s", "ArrowDown", "s", "s"]:
        page.keyboard.press(key)
    check(first=4)
    page.keyboard.press("ArrowLeft")
    check(box=5, first=4)
    page.keyboard.press("ArrowRight")
    check(first=4)
    page.keyboard.press("q")
    check("a", 1, 4)
    page.keyboard.press("e")
    for _ in range(3):
        page.keyboard.press("w")
    for root in "bb b c cs d eb e f fs g gs a".split():
        for box in range(1, 6):
            for first in range(1, 5):
                check(root, box, first, link=False)
                if first < 4:
                    page.keyboard.press("s")
            for _ in range(3):
                page.keyboard.press("w")
            page.keyboard.press("d")
        page.keyboard.press("e")
    check()
    # 全240譜を切り替えた後もタブのタイトルは固定で、ファビコンと共有画像を取得できる。
    assert page.title() == "Pentatonic Phrases"
    for href in page.eval_on_selector_all("link[rel=icon]", "els => els.map(e => e.href)") + [
            url + "assets/og-image.png"]:
        response = page.request.get(href)
        assert response.ok and response.headers["content-type"].startswith("image/"), href
    for w, h in [(390, 844), (844, 390), (768, 1024), (1280, 720)]:
        page.set_viewport_size(dict(width=w, height=h))
        assert_no_overlap()
        page.screenshot(path=f"viewport-{w}-off.png")
        set_panel(True)
        page.locator("button[data-key=a]").click()
        check(box=5)
        assert page.locator("#box").inner_text() == "5 · 1 · 2"
        page.keyboard.press("s")
        check(box=5, first=2)
        assert panel_shown() and page.locator("#strings").inner_text() == "2–4弦"
        page.locator("button[data-key=w]").click()
        check(box=5)
        assert_no_overlap()
        page.screenshot(path=f"viewport-{w}.png")
        page.reload()
        check(box=5)
        assert_initial_view()
        set_panel(True)
        page.locator("button[data-key=d]").click()
        check()
        set_panel(False)
    # ハッシュ付きの直リンクもOFFで始まり、パネルを開くとその譜面の値を表示する。
    set_panel(True)
    page.goto(url + "#e/c34")
    page.reload()
    check("e", 3, 4)
    assert_initial_view()
    set_panel(True)
    assert [page.locator(f"#{i}").inner_text() for i in ("key", "box", "strings")] == \
        ["E", "3 · 4 · 5", "4–6弦"]
    assert page.locator("button[data-key=s]").is_disabled()
    # タッチでも切り替えられ、譜面とURLは変わらない。
    touch = browser.new_page(viewport=dict(width=390, height=844), has_touch=True, is_mobile=True)
    touch.goto(url + "#e/c34")
    for on in (True, False):
        touch.locator(".toggle").tap()
        assert touch.locator("#controls").is_visible() == on
        assert touch.url.endswith("#e/c34")
        assert touch.locator("img").get_attribute("src") == "scores/e/c34.svg"
    touch.close()
    assert not errors, errors
    browser.close()
server.shutdown()
