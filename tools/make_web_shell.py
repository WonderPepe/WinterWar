"""UX10: makes web/shell.html, the page shown while the browser version downloads.

    python3 tools/make_web_shell.py        (needs: pip install pillow fonttools brotli)

Takes web/shell_template.html (the one to edit) and puts the menu's first photo and the few letters the page needs
INTO it, so the page is one file: nothing to copy beside the export, and the photo is there before the big download
starts. Run it after changing the template or the menu's first photo, then export the web version again.
export_presets.cfg ("Web", Custom HTML Shell) points to web/shell.html."""
import base64, io, os, re
from fontTools import subset
from fontTools.ttLib import TTFont
from PIL import Image

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PHOTO = os.path.join(HERE, "assets/photos/menu_sa_kuva_a_128.jpg")  # MainMenu.PHOTOS[0]
PHOTO_QUALITY = 60
FONT_MENU = os.path.join(HERE, "web/OpenSans-SemiBold.woff2")  # letters only, SIL Open Font License 1.1
FONT_TYPED = os.path.join(HERE, "assets/fonts/FreeMonoBold.ttf")
LETTERS = "".join(chr(c) for c in range(0x20, 0x7F)) + "·–…"


def small_font(path: str) -> bytes:
    font = TTFont(path)
    options = subset.Options()
    options.flavor = "woff2"
    options.drop_tables += ["FFTM"]
    s = subset.Subsetter(options)
    s.populate(text=LETTERS)
    s.subset(font)
    font.flavor = "woff2"
    out = io.BytesIO()
    font.save(out)
    return out.getvalue()


def main() -> None:
    photo = io.BytesIO()
    Image.open(PHOTO).convert("RGB").save(photo, "WEBP", quality=PHOTO_QUALITY, method=6)
    parts = {"@PHOTO@": photo.getvalue(), "@FONT_MENU@": open(FONT_MENU, "rb").read(), "@FONT_TYPED@": small_font(FONT_TYPED)}
    html = open(os.path.join(HERE, "web/shell_template.html"), encoding="utf-8").read()
    html = html.replace(html[html.index("<!-- UX10"):html.index("-->") + 3],
                        "<!-- Made by tools/make_web_shell.py from web/shell_template.html: edit that one, not this. -->", 1)
    for word, data in parts.items():
        assert html.count(word) == 1, word
        html = html.replace(word, base64.b64encode(data).decode("ascii"))
        print("%-13s %4d kB" % (word.strip("@"), len(data) // 1000))
    assert not re.search(r"@[A-Z_]+@", html)
    with open(os.path.join(HERE, "web/shell.html"), "w", encoding="utf-8", newline="\n") as f:
        f.write(html)
    print("web/shell.html %d kB" % (len(html) // 1000))


main()
