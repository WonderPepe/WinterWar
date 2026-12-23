"""MB0 lab: finish the "Web Lab" export for the separate WinterWar-lab repository (never the production docs/).

    python3 lab/finish_lab_build.py export/lab <WinterWar-lab folder> "<build name, e.g. MP2b>"

- GODOT_CONFIG gets "persistentPaths": [] - the lab never reads or writes the browser storage (IndexedDB) it would
  otherwise share with the real game (same site, wonderpepe.github.io), so it can't touch a saved run or settings.
- <meta name="robots" content="noindex"> - search engines leave the lab page out.
- iPhone (MB4c, a tester: "Turn your phone sideways" stuck, the picture turned behind it): the canvas is taken out
  of the page's flow (position: fixed) – on iPhone Safari a canvas left at its upright size made the page itself
  that big, so the browser's window size never turned sideways and Godot (which sizes the canvas from it every
  frame) kept the upright picture. After a turn the size is read again a few times (iOS reports it late).
- MP2b: window.LAB_BUILD = the build's name (3rd argument) + date + pck size: the dip list shows which build was played.
- MP2c: window.LAB_LINKS counts the shaders the browser prepares (the dip list names them at a slow frame).
- copies the build + an empty .nojekyll into the lab repository folder.
"""
import json, os, shutil, sys, time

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
name = sys.argv[3] if len(sys.argv) > 3 else "no name"
stamp = time.strftime("%d %b %Y %H:%M", time.gmtime()) + " UTC"
build = "%s, %s, %d bytes" % (name, stamp, os.path.getsize(os.path.join(src, "index.pck")))
COUNT = ("window.LAB_LINKS = 0; (function () { var p = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype; if (!p) return; "
         "var o = p.linkProgram; p.linkProgram = function (x) { window.LAB_LINKS++; return o.call(this, x); }; "
         # MP2d: which one? its picture code's own names + with or without a lamp (worked out only when the list asks).
         "var q = p.shaderSource, last = ''; p.shaderSource = function (x, t) { last = t; return q.call(this, x, t); }; "
         "window.LAB_LAST = function () { var h = last.slice(0, 1500), m = (last.match(/\\bm_\\w+/g) || []).filter(function (n, i, a) { "
         "return a.indexOf(n) === i && !/albedo|metallic|roughness|uv|texture_|specular|point_size/.test(n); }).slice(0, 4); "
         "return (h.indexOf('DISABLE_LIGHT_OMNI') < 0 ? 'lamp' : 'no lamp') + (h.indexOf('USE_INSTANCING') < 0 ? '' : ', many') "
         "+ (h.indexOf('UNSHADED') < 0 ? '' : ', unshaded') + ' ' + m.join(' '); }; })();")
name_js = "window.LAB_BUILD = " + json.dumps(build).replace("<", "") + "; "
html = html.replace("</head>", "<script>" + name_js + COUNT + "</script></head>", 1)
html = html.replace("</head>", IPHONE + "\n\t</head>", 1)
os.makedirs(dst, exist_ok=True)
for name in os.listdir(src):
    if name.startswith("index.") and not name.endswith(".import"):
        shutil.copy2(os.path.join(src, name), os.path.join(dst, name))
open(os.path.join(dst, "index.html"), "w", encoding="utf-8").write(html)
open(os.path.join(dst, ".nojekyll"), "w").close()
print("lab build ready in", dst)
