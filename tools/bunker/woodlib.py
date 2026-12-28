"""L4 / L5: the building blocks of the log models – round logs, cut ends, sawn timber – used by tools/bunker/make_mesh.py and
tools/trench/make_mesh.py. Every piece goes into PARTS[part] (corners, normals, tangents, places in the picture sheet
bunker_wood.png, brightness, triangles, share of light it throws back). Metres."""
import numpy as np
rng = np.random.default_rng(144)
PARTS = {}
def parts(*names):
    for k in names: PARTS[k] = dict(v=[], n=[], t=[], uv=[], b=[], f=[], a=[], c=0)
nz = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)
FL = -1.4; DX0, DX1 = .5, 1.9; R0 = .106  # floor, door, a wall log's radius
# log courses: every 0.2 m, so centres at ..., -0.2, 0, 0.2, ...

def add(part, v, n, t, uv, f, b, albedo):
    d = PARTS[part]; v = np.asarray(v, float).reshape(-1, 3); m = len(v)
    d['v'].append(v); d['n'].append(np.broadcast_to(np.asarray(n, float), (m, 3)).copy()); d['t'].append(np.broadcast_to(np.asarray(t, float), (m, 4)).copy())
    d['uv'].append(np.asarray(uv, float).reshape(-1, 2)); d['b'].append(np.broadcast_to(np.asarray(b, float), (m,)).copy())
    f = np.asarray(f).reshape(-1, 3); d['f'].append(f + d['c']); d['a'].append(np.full(len(f), albedo)); d['c'] += m

def grid_faces(n, m):
    i = (np.arange(n)[:, None] * (m + 1) + np.arange(m)[None]).ravel()
    return np.concatenate([np.stack([i, i + 1, i + m + 2], 1), np.stack([i, i + m + 2, i + m + 1], 1)])

def log(part, p0, p1, r, face, half=True, seg=.42, sides=5, caps=(0, 0), row=None, wob=.010, taper=.05, b=None, cuts=()):
    """A round log. `face` = the way its visible side looks; half = only that side is made (wall logs)."""
    p0, p1 = np.array(p0, float), np.array(p1, float); L = np.linalg.norm(p1 - p0); ax = (p1 - p0) / L
    face = np.array(face, float); face = nz(face - ax * face.dot(ax)); side = np.cross(ax, face)
    n = max(int(round(L / seg)), 1); s = np.linspace(0, 1, n + 1)
    if len(cuts): s = np.unique(np.round(np.concatenate([s, [c for c in cuts if 0 < c < 1]]), 5)); n = len(s) - 1  # finer where the light changes
    th = np.radians(np.linspace(-86, 86, sides + 1)) if half else np.radians(np.linspace(-180, 180, sides + 1))
    tp = 1 - taper * (s if rng.random() < .5 else 1 - s); ph = rng.uniform(0, 6.28, 4); x = s * L
    bend = np.outer(np.sin(x*1.7 + ph[0]) * wob, face) + np.outer(np.sin(x*1.3 + ph[1]) * wob * .6, side)
    c = p0 + np.outer(x, ax) + bend * np.minimum(1, np.minimum(s, 1 - s) * 8)[:, None]
    rr = r * tp[:, None] * (1 + .028 * np.sin(x[:, None]*5 + 2*th + ph[2]) + .02 * np.sin(x[:, None]*9.3 - 3*th + ph[3]))
    if not half: rr[:, -1] = rr[:, 0]
    rad = np.cos(th)[:, None] * face + np.sin(th)[:, None] * side
    v = c[:, None] + rr[..., None] * rad[None]
    q = (np.degrees(th) / 180 + .5) if half else (np.degrees(th) + 180) / 360
    if rng.random() < .5: q = 1 - q
    if row is None: row = rng.integers(0, 4)
    d = 1 if rng.random() < .5 else -1; ul = 4.6 if half else 7.2
    uv = np.stack([np.repeat((rng.random() + d * x / ul)[:, None], len(th), 1), np.repeat(((row*160 + 4 + 152*q) / 1024)[None], n + 1, 0)], -1)
    b = rng.uniform(.80, 1.10) if b is None else b
    shade = 1 - .72 * np.clip((np.abs(np.degrees(th)) - 22) / 72, 0, 1)**1.7 if half else np.ones(len(th))  # dark in the seams
    add(part, v, np.broadcast_to(rad[None], v.shape).reshape(-1, 3), [*(ax * d), 1.], uv, grid_faces(n, len(th) - 1), np.repeat((b * shade)[None], n + 1, 0).ravel(), .30)
    for e, (cap, cc, sg) in enumerate([(caps[0], c[0], -1), (caps[1], c[-1], 1)]):
        if cap: disc(part, cc, r * tp[0 if e == 0 else -1], ax * sg, face)

def disc(part, c, R, n, up):
    """the sawn end of a log"""
    m = 10; up = nz(np.asarray(up, float)); s = np.cross(n, up); a = np.linspace(0, 2*np.pi, m, endpoint=False); a0 = rng.uniform(0, 6.28); k = rng.integers(0, 8)
    v = np.vstack([c, c + R * (np.cos(a)[:, None] * up + np.sin(a)[:, None] * s)])
    uv = np.vstack([[(k*128 + 64) / 2048, 960 / 1024], np.stack([(k*128 + 64 + 60*np.cos(a + a0)) / 2048, (960 + 60*np.sin(a + a0)) / 1024], 1)])
    add(part, v, n, [*up, 1.], uv, [[0, 1 + (j + 1) % m, 1 + j] for j in range(m)], np.r_[1.12, np.full(m, .86)] * rng.uniform(.88, 1.10), .45)

def rot(ax, deg):
    a = np.radians(deg); c, s = np.cos(a), np.sin(a)
    return {'x': np.array([[1, 0, 0], [0, c, -s], [0, s, c]]), 'y': np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]), 'z': np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])}[ax]

def box(part, c, size, R=None, b=None, skip='', seg=.45, moss=False):
    """Sawn timber; the grain runs along its longest side. skip = sides nobody sees, e.g. '-x+y'."""
    c = np.array(c, float); h = np.array(size, float) / 2; R = np.eye(3) if R is None else R; la = int(np.argmax(h)); b = rng.uniform(.82, 1.06) if b is None else b
    for a in range(3):
        for sg in (-1, 1):
            if ('-' if sg < 0 else '+') + 'xyz'[a] in skip: continue
            o = [k for k in range(3) if k != a]; p, q = (o if o[0] == la or a == la and h[o[0]] >= h[o[1]] else o[::-1])
            np_ = max(int(round(2*h[p] / seg)), 1); nq = max(int(round(2*h[q] / seg)), 1)
            P, Q = np.meshgrid(np.linspace(-1, 1, np_ + 1), np.linspace(-1, 1, nq + 1), indexing='ij')
            v = np.zeros(P.shape + (3,)); v[..., a] = sg * h[a]; v[..., p] = P * h[p]; v[..., q] = Q * h[q]
            n = np.zeros(3); n[a] = sg; t = np.zeros(3); t[p] = 1
            if moss: uv = np.stack([.53 + .44 * (P + 1) / 2, (900 + 116 * (Q + 1) / 2) / 1024], -1)
            elif a == la: k = rng.integers(0, 8); uv = np.stack([(k*128 + 64 + 40*P * min(h[p] / .1, 1)) / 2048, (960 + 40*Q * min(h[q] / .1, 1)) / 1024], -1)
            else:
                w = min(2*h[q] / .26, 1); v0 = rng.uniform(0, 1 - w)
                uv = np.stack([rng.random() + P * h[p] / 3.2, (640 + 128*rng.integers(0, 2) + 3 + 122 * (v0 + (Q + 1) / 2 * w)) / 1024], -1)
            f = grid_faces(np_, nq)
            if np.cross(v[0, 1] - v[0, 0], v[1, 1] - v[0, 0]).dot(n) < 0: f = f[:, ::-1]
            add(part, (v.reshape(-1, 3) @ R.T) + c, R @ n, [*(R @ t), 1.], uv, f, b, .06 if moss else .45)

def seam(part, a, x0, x1, y0, y1, at, sg):
    """the dark moss between the logs: a flat piece, axis a, looking to side sg"""
    c = np.zeros(3); s = np.full(3, .002); o = [k for k in range(3) if k != a]; c[a] = at - sg * .001
    c[o[0]], s[o[0]] = (x0 + x1) / 2, x1 - x0; c[o[1]], s[o[1]] = (y0 + y1) / 2, y1 - y0
    keep = ('+' if sg > 0 else '-') + 'xyz'[a]
    box(part, c, s, b=1.0, skip=''.join(x + y for x in '-+' for y in 'xyz' if x + y != keep), seg=.6, moss=True)
