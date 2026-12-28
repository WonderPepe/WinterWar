"""L4: builds the log bunker's picture (not its collision) and works out its light beforehand.
    pip install numpy embreex
    python3 tools/bunker/make_mesh.py [work folder, default /tmp/bunker]
then  godot --headless --path . --script tools/run.gd -- tools/build_bunker.gd   (turns the result into the game's files).
Two models, "inside" and "outside", one material. Metres; origin = the Bunker node (0 = ground level, -z = the enemy,
the room x +-2.5, z +-2.25, floor -1.4, ceiling 1.0, door x 0.5...1.9 in the back wall, firing hole x +-0.8, y 0.1...0.55).
Light: every corner sends rays; what gets out through the hole and the door is daylight, the rest bounces three times.
Vertex colour: r, g = the way most light comes from (octahedral), b = brightness of the piece / 1.25, a = sqrt(light).
Places in the picture sheet: see make_textures.py."""
import sys, os, numpy as np
from embreex import rtcore_scene as rtcs
from embreex.mesh_construction import TriangleMesh
from woodlib import *
WORK = sys.argv[1] if len(sys.argv) > 1 else '/tmp/bunker'; RAYS = 900
parts('inside', 'outside', 'core')

I, O, C = 'inside', 'outside', 'core'
ys = lambda y0, y1: np.arange(round(y0 / .2), round(y1 / .2) + 1) * .2
near = lambda *z: [(p + 2.35) / 4.7 for p in z]
# ===== inside: walls (5-6 cm of each log stands out of the wall) =====
for y in ys(-1.2, 1.0):
    y_ = y - .025 if y == 0 else y      # the log under the firing hole's sill lies a little lower
    if .1 < y < .7:
        for s in (-1, 1): log(I, *([(-2.6, y, -2.30), (-.86, y, -2.30)][::1] if s < 0 else [(.86, y, -2.30), (2.6, y, -2.30)]), R0, (0, 0, 1))
    else: log(I, (-2.6, y_, -2.30), (2.6, y_, -2.30), R0, (0, 0, 1))
for y in ys(-1.4, 1.0):
    for s in (-1, 1): log(I, (s*2.55, y, -2.33), (s*2.55, y, 2.33), R0, (-s, 0, 0), cuts=near(-1.9, -.9, .9, 1.9) if s > 0 else near(-1.9, 1.9))
for y in ys(-1.4, 1.0):
    log(I, (-2.6, y, 2.30), (DX0 - .07, y, 2.30), R0, (0, 0, -1)); log(I, (DX1 + .07, y, 2.30), (2.6, y, 2.30), R0, (0, 0, -1), seg=.3)
# ceiling logs: the inside part, then their ends outside
x = -3.28; k = 0
while x < 3.35:
    r = .108 + rng.uniform(-.007, .007); y = 1.075 + rng.uniform(-.008, .008); st = k * 7 + 11
    if abs(x) < 2.62: log(I, (x, y, -2.32), (x, y, 2.32), r, (0, -1, 0), taper=0, seg=.5)
    for s in (-1, 1):
        ze = s * (3.12 + rng.uniform(-.05, .05))
        if abs(x) < 3.1: log(O, (x, y, s*2.62), (x, y, ze), r, (0, -1, 0), taper=0, wob=0, seg=1, caps=(0, 1), sides=5)
    if abs(x) >= 3.1: log(O, (x, y, -3.12), (x, y, 3.12), r, (0, 1, 0), half=False, taper=0, seg=.9, sides=8, caps=(1, 1))
    x += 2*r - .004; k += 1
# three cross beams on posts; at the door the right end rests on the door's own post
BZ = [-1.78, .05, 1.9]
for z in BZ:
    log(I, (-2.52, .835, z), (2.52, .835, z), .14, (0, -1, 0), half=False, sides=10, seg=.36, wob=.010, row=[2, 1, 0][BZ.index(z)], b=1.08)
    for s in (-1, 1):
        if z == 1.9 and s == 1: continue
        log(I, (s*2.375, FL, z), (s*2.375, .76, z), .125, (s, 0, 0), half=False, sides=10, seg=.36, row=0 if z < 1 else 3, wob=.006, b=1.12)
# ===== firing hole, lined with sawn planks, wider inside =====
ang = np.degrees(np.arctan2(.8 - .555, .6)); Ls = np.hypot(.245, .62)
for s in (-1, 1):
    box(I, (s*.6975, .325, -2.47), (.035, .45, Ls), rot('y', s*ang), b=1.05, skip='-y+y' + ('+x' if s > 0 else '-x'), seg=.2)
    box(I, (s*.865, .325, -2.178), (.12, .63, .035), b=1.0, skip='-z', seg=.32)
box(I, (0, .077, -2.47), (1.72, .045, .68), b=.95, skip='-y', seg=.2); box(I, (0, .573, -2.47), (1.72, .045, .68), b=.9, skip='+y', seg=.2)
box(I, (0, .64, -2.176), (1.98, .15, .04), b=1.05, skip='-z', seg=.33); box(I, (0, .035, -2.176), (1.98, .10, .04), b=1.0, skip='-z', seg=.33)
# ===== door: sawn planks spiked to every log end, a round post against the wall inside and outside =====
for s, dx in ((-1, DX0), (1, DX1)):
    out = '-x' if s < 0 else '+x'
    box(I, (dx + s*.030, -.24, 2.318), (.09, 2.32, .355), b=1.12, skip='-y+y', seg=.3); box(I, (dx + s*.036, -.24, 2.675), (.09, 2.32, .350), b=.98, skip='-y+y' + out, seg=.3)
    box(I, (dx - s*.12, .835, 2.24), (.24, .055, .13), b=1.02, skip=out); box(I, (dx - s*.12, .835, 2.75), (.24, .055, .13), b=1.05, skip=out)
    log(I, (dx + s*.245, FL, 2.12), (dx + s*.245, .78, 2.12), .115, (0, 0, 1), half=False, sides=10, seg=.36, row=0 if s < 0 else 3, wob=.005, b=1.14)
    log(O, (dx + s*.245, -.15, 2.945), (dx + s*.245, .80, 2.945), .115, (0, 0, -1), half=False, sides=10, seg=.5, row=3 if s < 0 else 0, wob=.005, b=1.14)
box(I, (1.2, .905, 2.318), (1.56, .085, .355), b=1.0, skip='+y'); box(I, (1.2, .905, 2.675), (1.56, .085, .35), b=1.08, skip='+y')
log(O, (-.05, .86, 2.945), (2.45, .86, 2.945), .115, (0, 1, 0), half=False, sides=10, seg=.5, caps=(1, 1), row=2, wob=.005, b=1.1)
# ===== plank floor (its top 3 cm above the ground, like the collision box in the level) =====
x = -2.52; k = 0
while x < 2.52:
    w = min(rng.uniform(.17, .225), 2.53 - x); cut = [-.75, .75, 0., -1.2, 1.2][k % 5]; up = rng.uniform(-.003, .002)
    for z0, z1 in ((-2.28, cut), (cut, 2.2)):
        box(I, (x + w/2, FL + .015 + up + rng.uniform(-.002, .001), (z0 + z1) / 2), (w - .009, .03, z1 - z0 - .007), b=rng.uniform(.52, .80), skip='-y-x+x-z+z', seg=.42)
    x += w; k += 1
z = 2.205
while z < 2.82:
    w = min(rng.uniform(.16, .21), 2.87 - z); box(I, (1.2, FL + .016, z + w/2), (DX1 - DX0 + .02, .03, w - .009), b=rng.uniform(.5, .76), skip='-y-x+x-z' if z < 2.6 else '-y-x+x', seg=.42); z += w
seam(I, 1, -2.55, 2.55, -2.3, 2.3, FL + .003, 1); seam(I, 1, DX0, DX1, 2.2, 2.85, FL + .003, 1)
# three spare planks stand against the right wall
for k, (z, a) in enumerate([(-1.05, 2.0), (-.85, 2.6), (-.69, 1.6)]):
    box(I, (2.385 - [0, .004, .0][k], -.50, z), (.028, 1.72 + .06*k, .12), rot('z', -a) @ rot('x', [1.5, -1, 2][k]), b=[.95, 1.08, .85][k], skip='+x-y')
# ===== outside: the same walls from the other side, notched corners with the log ends sticking out =====
for y in ys(0, 1.0):
    y_ = y - .02 if y == 0 else y
    if .1 < y < .7:
        log(O, (-3.27, y, -2.70), (-.66, y, -2.70), R0, (0, 0, -1), caps=(1, 0), seg=.65); log(O, (.66, y, -2.70), (3.27, y, -2.70), R0, (0, 0, -1), caps=(0, 1), seg=.65)
    else: log(O, (-3.27, y_, -2.70), (3.27, y_, -2.70), R0, (0, 0, -1), caps=(1, 1), seg=.65)
    log(O, (-3.27, y_, 2.70), (DX0 - .07, y_, 2.70), R0, (0, 0, 1), caps=(1, 0), seg=.65); log(O, (DX1 + .07, y_, 2.70), (3.27, y_, 2.70), R0, (0, 0, 1), caps=(0, 1), seg=.65)
    for s in (-1, 1):
        for z in (-2.70, 2.70):      # the part that sticks out past the corner is seen from behind too
            log(O, (s*2.95, y_, z), (s*3.27, y_, z), R0, (0, 0, -np.sign(z)), taper=0, wob=0, seg=1)
for y in (.1, .3, .5, .7, .9):
    for s in (-1, 1):
        log(O, (s*2.95, y, -2.98), (s*2.95, y, 2.98), R0, (s, 0, 0), caps=(1, 1), seg=.75)
        for z in (-1, 1): log(O, (s*2.95, y, z*2.62), (s*2.95, y, z*2.98), R0, (-s, 0, 0), taper=0, wob=0, seg=1)
for s in (-1, 1): box(O, (s*.615, .325, -2.80), (.10, .56, .04), b=.95, skip='+z'); 
box(O, (0, .625, -2.805), (1.55, .15, .045), b=1.0, skip='+z'); box(O, (0, .055, -2.80), (1.45, .08, .045), b=.9, skip='+z-y')
for z in (-3.02, 3.02):   # two logs round the edge of the roof hold its earth and snow
    log(O, (-3.45, 1.285, z), (3.45, 1.285, z), .115, (0, 0, np.sign(z)), caps=(1, 1), seg=.7); log(O, (-3.4, 1.49, z*.985), (3.4, 1.49, z*.985), .105, (0, .3, np.sign(z)), caps=(1, 1), seg=.7)
for x in (-3.3, 3.3):
    log(O, (x, 1.285, -2.9), (x, 1.285, 2.9), .115, (np.sign(x), 0, 0), seg=.7); log(O, (x*.985, 1.49, -2.9), (x*.985, 1.49, 2.9), .105, (np.sign(x), .3, 0), seg=.7)
# ===== moss between the logs =====
fi, fo = -2.262, -2.738
seam(I, 2, -2.55, 2.55, -1.4, .06, fi, 1); seam(I, 2, -2.55, 2.55, .64, 1.0, fi, 1)
seam(O, 2, -3, 3, -.1, .05, fo, -1); seam(O, 2, -3, 3, .60, 1.06, fo, -1)
for s in (-1, 1):
    a, b = sorted((s*.88, s*2.55)); seam(I, 2, a, b, .06, .64, fi, 1); a, b = sorted((s*.62, s*3)); seam(O, 2, a, b, .05, .60, fo, -1)
    seam(I, 0, -1.4, 1.0, -2.3, 2.3, s*2.512, -s); seam(O, 0, -.1, 1.06, -2.74, 2.74, s*2.99, s)
for a, b in ((-2.55, DX0 - .07), (DX1 + .07, 2.55)): seam(I, 2, a, b, -1.4, 1.0, 2.262, -1)
for a, b in ((-3, DX0 - .07), (DX1 + .07, 3)): seam(O, 2, a, b, -.1, 1.06, 2.738, 1)
seam(I, 1, -2.55, 2.55, -2.3, 2.3, 1.075, -1)
for a, b in ((-3.03, -2.7), (2.7, 3.03)): seam(O, 1, -3.3, 3.3, a, b, 1.09, -1)
for a, b in ((-3.3, -3), (3, 3.3)): seam(O, 1, a, b, -2.7, 2.7, 1.09, -1)
for s in (-1, 1): seam(O, 2, -3.3, 3.3, 1.06, 1.68, s*2.99, s); seam(O, 0, 1.06, 1.68, -2.99, 2.99, s*3.27, s)   # behind the roof's edge logs
# ===== the solid core, only for working out the light =====
def mb(x0, x1, y0, y1, z0, z1): box(C, ((x0+x1)/2, (y0+y1)/2, (z0+z1)/2), (x1-x0, y1-y0, z1-z0), b=1, seg=99, moss=True)
mb(-3, 3, -.1, .05, fo+.01, fi-.01); mb(-3, 3, -1.6, 0, -2.45, fi-.01); mb(-3, 3, .61, 1.05, fo+.01, fi-.01)
for s in (-1, 1):
    a, b = sorted((s*.92, s*3)); mb(a, b, .05, .61, fo+.01, fi-.01); a, b = sorted((s*2.525, s*2.97)); mb(a, b, -1.6, 1.05, -2.7, 2.7)
mb(-3, DX0-.08, -1.6, 1.05, 2.275, 2.725); mb(DX1+.08, 3, -1.6, 1.05, 2.275, 2.725); mb(-3.25, 3.25, 1.10, 1.70, -2.95, 2.95)

# ===== light =====
col = lambda k: np.concatenate([np.concatenate(PARTS[p][k]) for p in PARTS])
V, N, AL = col('v'), nz(col('n')), col('a'); off = np.cumsum([0] + [PARTS[p]['c'] for p in PARTS])
F = np.concatenate([np.concatenate(PARTS[p]['f']) + off[i] for i, p in enumerate(PARTS)]); nf = len(F)
gq = lambda x0, x1, z0, z1, y: np.array([[x0, y, z0], [x1, y, z0], [x1, y, z1], [x0, y, z1]], float)
wall = lambda a, b: np.array([[a[0], 0, a[1]], [b[0], 0, b[1]], [b[0], FL, b[1]], [a[0], FL, a[1]]], float)
snow = [gq(-60, 60, -60, -2.7, 0), gq(-60, -2.9, -2.7, 60, 0), gq(2.9, 60, -2.7, 60, 0), gq(-2.9, .5, 2.7, 4.7, 0), gq(1.9, 2.9, 2.7, 4.7, 0), gq(-2.9, 2.9, 6.2, 60, 0), gq(-60, 60, 2.4, 6.2, FL)]
trench = [wall((.5, 2.75), (.5, 4.7)), wall((1.9, 2.75), (1.9, 4.7)), wall((-2.9, 6.2), (2.9, 6.2)), wall((-2.9, 4.7), (.5, 4.7)), wall((1.9, 4.7), (2.9, 4.7))]
qv = np.concatenate(snow + trench); qf = np.concatenate([[[4*i, 4*i+1, 4*i+2], [4*i, 4*i+2, 4*i+3]] for i in range(len(snow) + len(trench))]); ns = 2 * len(snow)
scene = rtcs.EmbreeScene(); TriangleMesh(scene, np.concatenate([V[F], qv[qf]]).astype('f4'))
u1 = (np.arange(RAYS) + .5) / RAYS; u2 = (np.arange(RAYS) * .6180339887) % 1; jit = np.random.default_rng(1).random(len(V))
direct = np.zeros(len(V)); bent = np.zeros((len(V), 3)); hits = np.empty((len(V), RAYS), 'i4')
for a in range(0, len(V), 3000):
    b = min(a + 3000, len(V)); n = N[a:b]
    r = np.sqrt(u1); ph = 2*np.pi * ((u2 + jit[a:b, None]) % 1)
    t = nz(np.cross(n, np.where(np.abs(n[:, :1]) > .8, [[0, 1., 0]], [[1., 0, 0]]))); bt = np.cross(n, t)
    d = (r*np.cos(ph))[..., None] * t[:, None] + (r*np.sin(ph))[..., None] * bt[:, None] + np.sqrt(1 - u1)[None, :, None] * n[:, None]
    o = (V[a:b] + n * .012)[:, None] + d * .004
    h = scene.run(np.broadcast_to(o, d.shape).reshape(-1, 3).astype('f4'), d.reshape(-1, 3).astype('f4')).reshape(b - a, RAYS); hits[a:b] = h
    L = np.where(h < 0, np.where(d[..., 1] > -.02, 1., .7), np.where(h >= nf + ns, .35, np.where(h >= nf, .62, 0.)))
    direct[a:b] = L.mean(1); bent[a:b] = (L[..., None] * d).sum(1)
E = direct.copy(); inner = (hits >= 0) & (hits < nf)
for _ in range(3): E = direct + np.where(inner, (E[F].mean(1) * AL)[np.clip(hits, 0, nf - 1)], 0).mean(1)
bent = nz(bent + N * 1e-3 * RAYS)
p = bent / np.abs(bent).sum(1, keepdims=True); o = np.where(p[:, 1:2] < 0, (1 - np.abs(p[:, [2, 0]])) * np.where(p[:, [0, 2]] >= 0, 1, -1), p[:, [0, 2]])
os.makedirs(WORK, exist_ok=True); bright = col('b'); tang = col('t'); uvs = col('uv')
for i, part in enumerate((I, O)):
    a, b = off[i], off[i + 1]; f = np.concatenate(PARTS[part]['f'])
    fn = np.cross(V[a:b][f[:, 1]] - V[a:b][f[:, 0]], V[a:b][f[:, 2]] - V[a:b][f[:, 0]]); wrong = (fn * N[a:b][f].sum(1)).sum(1) > 0
    f = np.where(wrong[:, None], f[:, ::-1], f)   # Godot: the front is clockwise
    f = f[np.linalg.norm(fn, axis=1) > 1e-9]
    c = np.concatenate([o[a:b] * .5 + .5, np.clip(bright[a:b] / 1.25, 0, 1)[:, None], np.clip(np.sqrt(E[a:b]), 0, 1)[:, None]], 1)
    for name, arr in (('v', V[a:b]), ('n', N[a:b]), ('t', tang[a:b]), ('uv', uvs[a:b]), ('c', c)): arr.astype('f4').tofile(f'{WORK}/{part}.{name}')
    f.astype('i4').tofile(f'{WORK}/{part}.i')
    print(part, 'triangles', len(f), 'corners', b - a, 'light, middle value %.3f' % np.median(E[a:b]))
