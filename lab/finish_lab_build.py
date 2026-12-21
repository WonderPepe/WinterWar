"""MB0 lab: finish the "Web Lab" export for the separate WinterWar-lab repository (never the production docs/).

    python3 lab/finish_lab_build.py export/lab <WinterWar-lab folder>

- GODOT_CONFIG gets "persistentPaths": [] - the lab never reads or writes the browser storage (IndexedDB) it would
  otherwise share with the real game (same site, wonderpepe.github.io), so it can't touch a saved run or settings.
- <meta name="robots" content="noindex"> - search engines leave the lab page out.
- iPhone (MB4c, a tester: "Turn your phone sideways" stuck, the picture turned behind it): the canvas is taken out
  of the page's flow (position: fixed) – on iPhone Safari a canvas left at its upright size made the page itself
  that big, so the browser's window size never turned sideways and Godot (which sizes the canvas from it every
  frame) kept the upright picture. After a turn the size is read again a few times (iOS reports it late).
- copies the build + an empty .nojekyll into the lab repository folder.
"""
import os, shutil, sys

src, dst = sys.argv[1], sys.argv[2]
html = open(os.path.join(src, "index.html"), encoding="utf-8").read()
key = "const GODOT_CONFIG = {"
assert key in html and '"persistentPaths"' not in html
html = html.replace(key, key + '"persistentPaths":[],', 1)
html = html.replace("<head>", '<head>\n\t\t<meta name="robots" content="noindex">', 1)
IPHONE = ("<style>html, body { width: 100%; height: 100%; } #canvas { position: fixed !important; left: 0 !important; top: 0 !important; }</style>"
          "<script>window.addEventListener('orientationchange', function () { [150, 400, 900, 1600].forEach("
          "function (ms) { setTimeout(function () { window.scrollTo(0, 0); window.dispatchEvent(new Event('resize')); }, ms); }); });</script>")
assert "</head>" in html
html = html.replace("</head>", IPHONE + "\n\t</head>", 1)
os.makedirs(dst, exist_ok=True)
for name in os.listdir(src):
    if name.startswith("index.") and not name.endswith(".import"):
        shutil.copy2(os.path.join(src, name), os.path.join(dst, name))
open(os.path.join(dst, "index.html"), "w", encoding="utf-8").write(html)
open(os.path.join(dst, ".nojekyll"), "w").close()
print("lab build ready in", dst)
