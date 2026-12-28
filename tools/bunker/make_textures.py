"""L4: the wood of the log bunker – one picture sheet for everything (logs, sawn planks, cut ends, moss).
The bark is cut out of the owner's photo SA-kuva 65411 (CC BY 4.0): four logs, unrolled, cleaned and coloured.
    python3 tools/bunker/make_textures.py [photo]      (default: assets_source/SA_Kuva_65411.jpg)
Writes assets/textures/bunker_wood.png and bunker_wood_normal.png (2048 x 1024, the relief half of that). The sheet, from the top (pixels):
    0-640    four rows of 160: round logs, HALF the way round; 2048 px = 4.6 m along the log (repeats)
    640-896  two rows of 128: sawn planks, 0.26 m wide; 2048 px = 3.2 m (repeats)
    896-1024 squares of 128: eight cut log ends (x 0-1024), then a strip of moss (x 1024-2048)
make_mesh.py uses the same numbers."""
import sys, cv2, numpy as np
PHOTO = sys.argv[1] if len(sys.argv) > 1 else 'assets_source/SA_Kuva_65411.jpg'
OUT = 'assets/textures/'
rng = np.random.default_rng(1940)
im = cv2.imread(PHOTO, 0); S = im.shape[1] / 1904  # places in the photo are written for a 1904 px wide copy

def crop(x0, y0, x1, y1, rot=False):
    c = im[int(y0*S):int(y1*S), int(x0*S):int(x1*S)]
    return cv2.rotate(c, cv2.ROTATE_90_COUNTERCLOCKWISE) if rot else c

def clean(c, extra=()):
    """dust and scratches of the negative painted over, film grain taken down"""
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (17, 17))
    m = (cv2.morphologyEx(cv2.GaussianBlur(c, (0, 0), 1.2), cv2.MORPH_TOPHAT, k) > 38).astype('u1')
    c = cv2.inpaint(c, cv2.dilate(m, np.ones((9, 9), 'u1')), 7, cv2.INPAINT_TELEA)
    for x0, y0, x1, y1 in extra:
        m = np.zeros(c.shape, 'u1'); m[int(y0*S):int(y1*S), int(x0*S):int(x1*S)] = 1
        c = cv2.inpaint(c, m, 9, cv2.INPAINT_TELEA)
    return cv2.fastNlMeansDenoising(c, None, 9, 5, 15)

def unroll(c, W, H, deg=60):
    """a round log seen from the side -> its bark laid flat"""
    h, w = c.shape
    ys = (np.sin(np.radians(np.linspace(-deg, deg, H))) * .5 + .5) * (h - 1)
    mx = np.repeat(np.linspace(0, w - 1, W)[None], H, 0).astype('f4'); my = np.repeat(ys[:, None], W, 1).astype('f4')
    return cv2.remap(c, mx, my, cv2.INTER_CUBIC)

def flat(c, s):
    """takes away the photo's own light and shade; returns about -1.8 (dark bark) ... 1.8 (bare wood)"""
    p = cv2.copyMakeBorder(np.pad(c.astype('f4'), ((0, 0), (300, 300)), mode='wrap'), 150, 150, 0, 0, cv2.BORDER_REFLECT)
    d = c - cv2.GaussianBlur(p, (0, 0), sigmaX=s*2, sigmaY=s)[150:-150, 300:-300]
    return d / (np.percentile(np.abs(d), 90) + 1e-3)

def noise(h, w, sx, sy, seed):
    n = np.random.default_rng(seed).normal(size=(h, w)).astype('f4')
    n = cv2.GaussianBlur(np.tile(n, (1, 3)), (0, 0), sigmaX=sx, sigmaY=sy)[:, w:2*w]
    return n / n.std()

def ramp(t, stops):
    xs = [s[0] for s in stops]
    return np.stack([np.interp(t, xs, [s[1][k] for s in stops]) for k in range(3)], -1)

def join(parts, ov):
    """strips one after another, blended into each other – and the last into the first, so the row repeats"""
    n = len(parts); W = parts[0].shape[1] - ov; a = np.linspace(0, 1, ov)[None]; a = a*a*(3 - 2*a); out = []
    for i in range(n):
        o = parts[i][:, :W].astype('f4').copy()
        o[:, :ov] = parts[i-1][:, W:] * (1 - a) + parts[i][:, :ov] * a
        out.append(o)
    return np.concatenate(out, 1)

# worked out at twice the size, made smaller at the end
X2, LH, PH = 4096, 320, 256
BARK = [(-1.8, (.190, .152, .122)), (-.8, (.270, .215, .170)), (-.1, (.345, .277, .217)), (.45, (.415, .336, .258)), (1.0, (.505, .418, .318)), (1.8, (.59, .50, .385))]
WOOD = [(-2, (.27, .205, .15)), (-.5, (.45, .36, .265)), (.4, (.57, .47, .355)), (2, (.68, .58, .45))]
OV = 260; w = X2 // 2 + OV
A, B, C, D = [unroll(clean(crop(*c), e), w, LH) for c, e in [
    ((1452, 690, 1600, 1690, True), ()),                              # post right of the doorway: big bare patches
    ((300, 540, 1560, 650), ()),                                      # the second cross beam
    ((120, 300, 1840, 452), [(860, 125, 930, 152)]),                  # the front cross beam
    ((1690, 640, 1872, 1700, True), [(230, 122, 268, 182), (20, 10, 75, 80)])]]  # the thick post on the right
rows, hs = [], []
for i, parts in enumerate([(A, B), (C, D), (B[::-1, ::-1], D[::-1]), (A[::-1], C[::-1, ::-1])]):
    t = flat(join(parts, OV), 75)
    grain = noise(LH, X2, 26, 1.0, i) * .5 + noise(LH, X2, 9, .9, i + 9) * .5
    fine = noise(LH, X2, 1.6, 1.4, i + 20); peeled = 1 / (1 + np.exp(-(t - .42) * 5))
    c = ramp(np.clip(t + grain * (.10 + .10 * peeled) + fine * .10 * (1 - peeled), -1.8, 1.8), BARK)
    rows.append(c * (1 + noise(LH, X2, 120, 25, i + 40)[..., None] * .045 * np.array([1.2, .9, .6])))
    hs.append(-peeled * 1.0 + fine * .10 * (1 - peeled) + t * .12 * (1 - peeled) + grain * .05)
for i in range(2):
    y, x = np.mgrid[0:PH, 0:X2].astype('f4')
    g = np.sin((y + noise(PH, X2, 160, 30, 60 + i) * 9) * .21 + noise(PH, X2, 200, 12, 70 + i) * .7) * .33 + noise(PH, X2, 60, .9, 80 + i) * .28
    for k in range(9):
        cx, cy, r = X2 * (k + rng.uniform(.15, .85)) / 9, rng.uniform(40, 216), rng.uniform(7, 13)
        d = np.hypot((x - cx) / 1.5, y - cy) / r; g += -2.6 * np.exp(-d**4) - .5 * np.exp(-(d - 1.6)**2 * 3)
    rows.append(ramp(np.clip(g + noise(PH, X2, 3, 2, 90 + i) * .08 + noise(PH, X2, 150, 60, 95 + i) * .18, -2, 2), WOOD)); hs.append(g * .35)
N = 256; ends = np.zeros((N, X2, 3), 'f4'); eh = np.zeros((N, X2), 'f4')
for i in range(8):
    y, x = (np.mgrid[0:N, 0:N].astype('f4') - N/2 + .5) / (N/2)
    x += rng.uniform(-.08, .08); y += rng.uniform(-.08, .08); a = np.arctan2(y, x)
    r = np.hypot(x, y) * (1 + .03 * np.cos(2*a + i) + .02 * np.cos(3*a + 2*i))
    g = np.sin(np.abs(r + noise(N, N, 15, 15, 100 + i) * .006)**.9 * 2*np.pi*rng.uniform(9, 13) + noise(N, N, 30, 30, 110 + i)) * .30 + noise(N, N, 1.5, 1.5, 120 + i) * .12
    g -= np.clip((.55 - r) * 6, 0, 1) * .45 + rng.uniform(-.25, .25)
    for k in range(rng.integers(3, 7)):
        a0 = rng.uniform(-np.pi, np.pi); da = np.angle(np.exp(1j * (a - a0 - .05 * np.sin(r*9 + k)))); L = rng.uniform(.35, .95)
        g -= 1.9 * np.exp(-(da * r / (.010 + .014 * r))**2) * (r < L) * np.clip(r * 6, 0, 1)
    ends[:, i*N:(i+1)*N] = ramp(np.clip(g, -2, 2), WOOD); eh[:, i*N:(i+1)*N] = g * .5
q = noise(N, X2, 5, 4, 200) * .5 + noise(N, X2, 2, 2, 201) * .5
ends[:, X2//2:] = ramp(np.clip(q, -2, 2), [(-2, (.045, .040, .028)), (0, (.095, .085, .058)), (2, (.165, .145, .095))])[:, X2//2:]; eh[:, X2//2:] = q[:, X2//2:] * .4
rows.append(ends); hs.append(eh)

def bend(h, s):
    h = cv2.GaussianBlur(h.astype('f4'), (0, 0), 1.0)
    n = np.stack([-cv2.Sobel(h, cv2.CV_32F, 1, 0) / 8 * s, -cv2.Sobel(h, cv2.CV_32F, 0, 1) / 8 * s, np.ones_like(h)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True) * .5 + .5
def save(name, c, size=(2048, 1024)):
    c = cv2.resize(np.clip(c, 0, 1).astype('f4'), size, interpolation=cv2.INTER_AREA)
    cv2.imwrite(OUT + name, (c[..., ::-1] * 255 + .5).astype('u1'))
save('bunker_wood.png', np.concatenate(rows)); save('bunker_wood_normal.png', np.concatenate([bend(h, 5.5) for h in hs]), (1024, 512))  # half the size: 1.5 MB less to download, looks the same
print('ok')
