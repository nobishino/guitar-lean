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

    check()
    page.screenshot(path="desktop.png")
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
    for w, h in [(390, 844), (844, 390), (768, 1024), (1280, 720)]:
        page.set_viewport_size(dict(width=w, height=h))
        page.locator("button[data-key=a]").click()
        check(box=5)
        page.reload()
        check(box=5)
        page.locator("button[data-key=d]").click()
        check()
        page.screenshot(path=f"viewport-{w}.png")
        assert page.evaluate("document.documentElement.scrollWidth<=innerWidth && "
                             "document.documentElement.scrollHeight<=innerHeight")
    assert not errors, errors
    browser.close()
server.shutdown()
