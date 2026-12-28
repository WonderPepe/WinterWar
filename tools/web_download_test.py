"""UX10: tests the page shown while the browser version downloads (web/shell.html).
Usage, from the project folder after exporting to export/web/:
    python3 tools/web_download_test.py            (needs: pip install playwright numpy pillow)
A local web server sends the game packed (gzip, like GitHub Pages) and slowly. Checks: the photo and title are there
before the game; the bar and the megabytes; "Starting the game..."; the menu lies exactly under the page (computer,
phone upright / sideways, tablet), so nothing jumps; the page is gone afterwards; a failed download shows a message.
Pictures: tools/shots/download_*.png."""
import gzip, http.server, io, os, re, sys, threading, time
import numpy as np
from PIL import Image
from playwright.sync_api import sync_playwright

ROOT = os.path.join(os.getcwd(), "export", "web")
SHOTS = os.path.join(os.getcwd(), "tools", "shots")
PORT = 8063
MODE = {"seconds": 0.0, "broken": False}
PACKED = {}
fails = 0


def check(ok, text):
    global fails
    print(("PASS  " if ok else "FAIL  ") + text)
    fails += 0 if ok else 1


class Server(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k):
        super().__init__(*a, directory=ROOT, **k)

    def log_message(self, *a):
        pass

    def do_GET(self):
        name = self.path.split("?")[0].lstrip("/")
        if name not in PACKED:
            return super().do_GET()
        if MODE["broken"] and name.endswith(".pck"):
            return self.send_error(404)
        data = PACKED[name]
        self.send_response(200)
        self.send_header("Content-Type", "application/wasm" if name.endswith("wasm") else "application/octet-stream")
        self.send_header("Content-Encoding", "gzip")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        try:
            for i in range(40):
                self.wfile.write(data[len(data) * i // 40:len(data) * (i + 1) // 40])
                time.sleep(MODE["seconds"] / 40)
        except OSError:
            pass


# The menu's "I am ready" is caught, so that the page and the menu under it can be compared.
CATCH = """(() => { let real = null; window.menuSaidReady = false; window.letPageGo = () => real();
Object.defineProperty(window, 'summaMenuReady', { get: () => (() => { window.menuSaidReady = true; }), set: f => { real = f; } }); })();"""


def grey(png):
    return np.asarray(Image.open(io.BytesIO(png)).convert("L")).astype(int)


def shift_of(a, b):
    """How many pixels picture b must move to fit a (0, 0 = nothing jumps)."""
    best = None
    for dy in range(-6, 7):
        for dx in range(-6, 7):
            d = np.abs(np.roll(b, (dy, dx), (0, 1))[8:-8, 8:-8] - a[8:-8, 8:-8]).mean()
            if best is None or d < best[0]:
                best = (d, dx, dy)
    return best


def main():
    os.makedirs(SHOTS, exist_ok=True)
    for n in ("index.pck", "index.wasm"):
        PACKED[n] = gzip.compress(open(os.path.join(ROOT, n), "rb").read(), 6)
    real_mb = sum(map(len, PACKED.values())) / 1048576
    threading.Thread(target=http.server.ThreadingHTTPServer(("127.0.0.1", PORT), Server).serve_forever, daemon=True).start()
    phone = dict(is_mobile=True, has_touch=True, device_scale_factor=2)
    screens = {"computer": (1280, 720, {}), "computer_big": (1920, 1080, {}), "computer_4_3": (1024, 768, {}),
               "phone_up": (390, 844, phone), "phone_small": (360, 640, phone), "phone_side": (844, 390, phone),
               "tablet_up": (768, 1024, phone), "tablet_side": (1024, 768, phone)}
    with sync_playwright() as p:
        browser = p.chromium.launch(args=["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader",
                                          "--ignore-gpu-blocklist"])
        for name, (w, h, extra) in screens.items():
            MODE.update(seconds=5.0 if name in ("computer", "phone_up") else 0.0, broken=False)
            ctx = browser.new_context(viewport={"width": w, "height": h}, **extra)
            page = ctx.new_page()
            errors = []
            page.on("pageerror", lambda e: errors.append(str(e)))
            page.on("console", lambda m: errors.append(m.text) if m.type == "error" else None)
            page.add_init_script(CATCH)
            page.goto(f"http://127.0.0.1:{PORT}/index.html", wait_until="commit")
            if MODE["seconds"]:
                page.wait_for_function("document.getElementById('status-numbers')?.textContent.includes('MB')", timeout=15000)
                time.sleep(1.5)
                words = page.inner_text("#status-load")
                page.screenshot(path=os.path.join(SHOTS, f"download_{name}.png"))
                drawn = page.evaluate("(() => { const i = document.getElementById('status-photo'); return i.complete && i.naturalWidth; })()")
                check(drawn == 1920, f"{name}: the photo is there while the game downloads")
                m = re.search(r"(\d+) % · (\d+) of (\d+) MB", words)
                check(m and "Downloading the game" in words and 0 < int(m[1]) < 100 and int(m[3]) == round(real_mb)
                      and abs(int(m[2]) - real_mb * int(m[1]) / 100) < 1.5, f"{name}: '{' '.join(words.split())}' (really {real_mb:.1f} MB)")
            page.wait_for_function("window.menuSaidReady", timeout=90000)
            check(page.inner_text("#status-text") == "Starting the game…" and page.inner_text("#status-numbers") == "", f"{name}: 'Starting the game…' until the menu is ready")
            page.evaluate("document.getElementById('status-load').style.visibility = 'hidden'")
            over = page.screenshot(timeout=120000)
            boxes = page.evaluate("""['.top', '.big', '.sub'].map(s => { const r = document.querySelector('#status-title ' + s).getBoundingClientRect();
                return [r.left, r.top, r.right, r.bottom]; })""")
            page.evaluate("document.getElementById('status').style.visibility = 'hidden'")
            time.sleep(0.5)
            menu = page.screenshot(timeout=120000)
            Image.open(io.BytesIO(menu)).save(os.path.join(SHOTS, f"download_{name}_menu.png"))
            Image.open(io.BytesIO(over)).save(os.path.join(SHOTS, f"download_{name}_page.png"))
            a, b, k = grey(over), grey(menu), extra.get("device_scale_factor", 1)
            shifts = []
            for x0, y0, x1, y1 in boxes:
                s = np.s_[max(0, int((y0 - 8) * k)):int((y1 + 8) * k), max(0, int((x0 - 8) * k)):int((x1 + 8) * k)]
                shifts.append(shift_of(a[s], b[s]))
            check(all(abs(dx) <= 2 * k and abs(dy) <= 2 * k for _, dx, dy in shifts), f"{name}: the title doesn't jump "
                  + " ".join(f"({dx},{dy}: {d:.1f})" for d, dx, dy in shifts))
            # (Beside a sideways phone's note only the photo's left edge is free. A phone rounds to half a pixel.)
            x0, x1 = (0.02, 0.17) if extra and w > h else (0.45, 0.95)
            y = np.s_[int(h * k * 0.72):int(h * k * 0.9), int(w * k * x0):int(w * k * x1)]
            d, dx, dy = shift_of(a[y], b[y])
            check(abs(dx) < k and abs(dy) < k and np.abs(a[y] - b[y]).mean() < 4.0, f"{name}: the photo doesn't jump ({dx},{dy}, difference {np.abs(a[y] - b[y]).mean():.1f} of 255)")
            page.evaluate("document.getElementById('status').style.visibility = ''; window.letPageGo()")
            time.sleep(1.5)
            check(page.query_selector("#status") is None, f"{name}: the page is gone, the menu is free")
            if name == "computer":
                before = grey(page.screenshot(timeout=120000))
                page.mouse.click(260, 368)  # NEW CAMPAIGN
                time.sleep(1.0)
                check(np.abs(grey(page.screenshot(timeout=120000)) - before).mean() > 3.0, "computer: a click reaches the menu (NEW CAMPAIGN opens)")
            check(not errors, f"{name}: no errors {errors[:2]}")
            ctx.close()
        # A download that fails.
        MODE.update(seconds=0.0, broken=True)
        page = browser.new_page(viewport={"width": 1280, "height": 720})
        page.goto(f"http://127.0.0.1:{PORT}/index.html", wait_until="commit")
        page.wait_for_selector("#status-notice", state="visible", timeout=60000)
        page.screenshot(path=os.path.join(SHOTS, "download_failed.png"))
        check("index.pck" in page.inner_text("#status-notice") and page.is_hidden("#status-load"), "a failed download: '%s'" % page.inner_text("#status-notice").strip())
        browser.close()
    print("RESULT:", "OK" if fails == 0 else f"FAILED ({fails})")
    sys.exit(1 if fails else 0)


main()
