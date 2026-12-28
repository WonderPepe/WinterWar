"""L5: the walls of the trench as if dug in a hurry – picture only (collision and navmesh stay the old flat walls).
    pip install numpy embreex
    python3 tools/trench/make_mesh.py [work folder, default /tmp/trench_l5]
then  godot --headless --path . --script tools/run.gd -- tools/build_trench.gd
Three kinds of wall (`zone`): 2 = log walls (the important places), 1 = half finished, 0 = bare earth. Two parts:
  earth  one unbroken skin along every wall line: floor edge, dug wall, ragged edge with thrown-up soil; + stones
  wood   logs, posts, the round poles in the small corner notches, roots, the slats of the walkway
cut into PIECES along the line, so that what is out of view is not drawn. World metres (0 = ground level, floor -1.4, +z = the rear).
wall_lines.json: every wall of the trench seen from above [x0, z0, x1, z1, nx, nz], n = into the trench (read once from the baked
CSG mesh; only changes if the trench itself is dug differently).
Vertex colours: wood like the bunker (woodlib / bunker_wood.gdshaderinc); earth: r = 1 for a stone, b = how snowy / 1.25, a = sqrt(light)."""
import sys, os, json, numpy as np
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'bunker'))
from embreex import rtcore_scene as rtcs
from embreex.mesh_construction import TriangleMesh
from woodlib import *
WORK = sys.argv[1] if len(sys.argv) > 1 else '/tmp/trench_l5'; RAYS = 400
rng.bit_generator.state = np.random.default_rng(7).bit_generator.state
parts('wood', 'earth')
LINES = np.array(json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'wall_lines.json'))))
ENDS = []   # wall ends that belong together get exactly the same place
for s in LINES:
    for e in (0, 1):
        p = s[2*e:2*e+2]
        if abs(abs(p[0]) - 80) < 1 and p[1] > 68: p[1] = 69.55      # the four ramps: up to where they reach the ground
        elif p[1] > 110: p[1] = 111.55
        for q in ENDS:
            if np.hypot(*(p - q)) < .1: p[:] = q; break
        else: ENDS.append(p.copy())
ramp = lambda x, z: FL + max(0, z - 65 if abs(abs(x) - 80) < 1.2 else z - 107)*(-FL/4.5)   # height of the floor (the ramps)
POST_X = (-64., -23.5, 24., 64.)   # the firing positions
PIECES = [-101.5, -76, -56, -36, -18, 0, 18, 36, 56, 76, 101.5]; REAR_Z = 68.5   # main line cut at these x; the two ways to the rear are one piece each
# where the walls stand (also in scripts/world/trench_walls.gd: keep both the same!)
LOGS = [(0., 17.5), (-31., 3.2)] + [(x, 5.) for x in POST_X]; HALF = 5.5; REAR_HALF = [(66., 1.5), (81.5, 3.5)]
def zone(x, z):
    if z > 66.5: return 1 if abs(x) < 60 and any(abs(z - c) < w for c, w in REAR_HALF) else 0
    d = min(abs(x - c) - w for c, w in LOGS)
    return 2 if d < 0 else 1 if d < HALF else 0

# ===== logs and posts =====
ends = {}
for s in LINES:
    for e in (0, 1): ends.setdefault(tuple(np.round(s[2*e:2*e+2], 1)), []).append(s)
def sticks_out(s, e):   # does the wall turn away here, a corner standing out into the trench?
    p = s[2*e:2*e+2]
    return any((q[2:4] + q[0:2] - 2*p) @ s[4:6] < -1e-3 for q in ends[tuple(np.round(p, 1))] if q is not s)
posts = []
def post(p, n, r, top, lean, row=None):
    if any((p[0]-a)**2 + (p[1]-b)**2 < .1 for a, b in posts) or ramp(*p) > min(top - .3, FL + .7): return
    if any(abs(p[0] - x) < .75 and p[1] < 58.2 for x in POST_X): top = min(top, -.02)   # none in front of a loophole
    posts.append(p); nn = np.array([n[0], 0, n[1]]); t = np.array([-n[1], 0, n[0]]) * rng.uniform(-.05, .05); q = np.array([p[0], 0, p[1]])
    log('wood', q + nn*lean + [0, FL - .02, 0], q + t - nn*.01 + [0, top, 0], r, nn, half=False, sides=6, seg=.8, row=row, wob=.012, b=rng.uniform(.92, 1.18), caps=(0, 1), taper=.10)
for s in LINES:
    a, b, n = s[:2], s[2:4], s[4:6]; L = np.hypot(*(b - a)); d = (b - a) / L; zn = zone(*((a + b) / 2))
    if zn == 0:
        if L > 2.5 and rng.random() < .45:   # a lonely post now and then
            p = a + d*rng.uniform(.5, L - .5) + n*.05; post(p, n, rng.uniform(.06, .075), rng.uniform(-.7, -.1), rng.uniform(0, .1))
        continue
    if L < .78:
        if zn == 2:   # the small notches at the corners: round poles side by side
            k = max(int(round(L / .135)), 1); r = L / k / 2 * 1.06
            for j in range(k):
                p = a + d*(j + .5)*L/k - n*(r*.45); log('wood', (p[0], FL, p[1]), (p[0], -.02 + rng.uniform(-.05, .04), p[1]), r, (n[0], 0, n[1]), sides=4, seg=1.4, taper=.06, wob=.004, b=rng.uniform(.8, 1.1), caps=(0, 1))
        continue
    ca, cb = sticks_out(s, 0), sticks_out(s, 1); R = .104; m = max(int(np.ceil(L / 4.6)), 1); J = np.linspace(0, 1, m + 1)
    A = a - d*(.02 if ca else .06) - n*(R*.48); B = b + d*(.02 if cb else .06) - n*(R*.48); low = rng.integers(3, 5)
    for i in range(7):
        if zn == 1 and (i < 7 - low or rng.random() < .16): continue   # half finished: only the lower logs, some missing, some slipped
        for j in range(m):
            p, q = A + (B - A)*J[j], A + (B - A)*J[j+1]; y = -.1 - .2*i + rng.normal(0, .006 if zn == 2 else .030, 2)
            log('wood', (p[0], y[0], p[1]), (q[0], y[1], q[1]), R*rng.uniform(.93, 1.06), (n[0], 0, n[1]), seg=1.6, sides=4, wob=.012, caps=(int(ca and j == 0), int(cb and j == m - 1)))
    k = max(int(round(L / (1.7 if zn == 2 else 2.3))), 1) if L > 1.3 else 0
    for j in range(k + 1):
        u = np.clip((.12 + (L - .24)*j/k if k else L/2) + rng.uniform(-.08, .08), .09, L - .09)
        post(a + d*u + n*.055, n, rng.uniform(.07, .085), rng.uniform(0, .07) if zn == 2 else rng.uniform(-.62, .03), .03 if zn == 2 else rng.uniform(0, .08), rng.integers(0, 4))
    for c, e, sg in ((ca, a, 1), (cb, b, -1)):
        if c: post(e + d*sg*.05 + n*.035, n, .078, rng.uniform(.02, .07) if zn == 2 else rng.uniform(-.4, .0), 0.)

# ===== the walkway: slats along the middle, whole at the log walls, gaps where half finished, a few left in bare earth =====
LINE = np.array([-100,61,-94,61,-91,58,-86,58,-83,61,-83,64,-77,64,-72,59,-67,60,-61,60,-57,63,-52,63,-52,59,-47,59,-47,63,-43,64,-37,64,-34,61,-28,61,-26,58,-21,58,-17,61,-9,61,-6,64,
    6,64,9,61,16,61,21,58,28,58,31,61,36,64,44,64,47,61,54,61,58,59,67,59,70,61,74,61,77,64,84,64,87,61,94,61,94,58,100,58], float).reshape(-1, 2)   # TRENCH_XZ in tools/build_scenes.gd
REAR = np.array([-40,64.4,-40,69,-44,73,-44,79,-38,85,-38,91,-43,96,-43,101,-40,104,-40,106.6], float).reshape(-1, 2)   # COMM_XZ
def walk(P):
    pts = []
    for i in range(len(P)):
        if i in (0, len(P) - 1): pts.append(P[i]); continue
        a, b, c = P[i-1:i+2]; la, lc = np.hypot(*(b - a)), np.hypot(*(c - b)); r = min(.8, la*.4, lc*.4); p0 = b + (a - b)/la*r; p1 = b + (c - b)/lc*r
        pts += [(1-t)**2*p0 + 2*t*(1-t)*b + t*t*p1 for t in np.linspace(0, 1, 7)]
    pts = np.array(pts); D = np.r_[0, np.cumsum(np.hypot(*np.diff(pts, axis=0).T))]; at = lambda u: np.array([np.interp(u, D, pts[:, k]) for k in (0, 1)])
    for u in np.arange(.1, D[-1] - .05, .158):
        p = at(u); d = at(u + .05) - p; z = zone(*p)
        if rng.random() < (.70, .34, .04)[z] or (z == 0 and int(u / 2.1) % 4): continue
        box('wood', (p[0], FL + .022, p[1]), (.105, .022, .74 + rng.uniform(-.05, .05)), rot('y', np.degrees(np.arctan2(-d[1], d[0])) + rng.normal(0, 1.6)), b=rng.uniform(.34, .62), skip='-y-z+z', seg=2)
walk(LINE); walk(REAR); walk(REAR * [-1, 1]); walk(np.array([[1.2, 63.6], [1.2, 62.45]]))
for x, z in ((-54.5, 63.), (51., 61.)): walk(np.array([[x, z + .5], [x, z + 5.]]))            # the two dead ends (SPURS)
for x in POST_X:
    i = [j for j in range(len(LINE) - 1) if LINE[j][0] <= x <= LINE[j+1][0]][0]; z = np.interp(x, LINE[i:i+2, 0], LINE[i:i+2, 1]); walk(np.array([[x, z - .5], [x, z - 2.5]]))

# ===== the earth =====
def noise(p, f, seed):   # smooth, -1 ... 1
    p = p*f + seed*17.3; i = np.floor(p).astype(int); t = p - i; t = t*t*(3 - 2*t); o = 0
    for c in np.ndindex(2, 2, 2):
        h = np.sin((i + c) @ [127.1, 311.7, 74.7] + seed) * 43758.5453
        o = o + (h - np.floor(h)) * np.prod(np.where(c, t, 1 - t), -1)
    return o*2 - 1
key = lambda p: (round(float(p[0]), 1), round(float(p[1]), 1)); left = [list(map(float, q)) for q in LINES]; loops = []; highest = [0., 0.]
while left:   # single walls -> unbroken lines round the trench
    ch = [left.pop()]; grow = True
    while grow:
        grow = False
        for k, q in enumerate(left):
            if key(q[:2]) == key(ch[-1][2:4]): ch.append(left.pop(k)); grow = True; break
            if key(q[2:4]) == key(ch[0][:2]): ch.insert(0, left.pop(k)); grow = True; break
    loops.append(ch)
NO_EDGE = [(p - 1.55, p + 1.55, 51, 58.2) for p in POST_X] + [(-3.3, 3.3, 56, 62.45)]   # the loopholes start at the ground; under the bunker
# the profile of the wall: how far into the trench, height (below 0: metres, above: share of the edge's height), how rough
ROWS = [(.42, FL - .01, .0), (.24, -1.375, .5), (.13, -1.27, .8), (.07, -1.0, 1.), (.045, -.62, 1.), (.05, -.27, 1.), (.055, -.05, 1.),
        (.01, .55, .8), (-.12, 1., .8), (-.30, .80, .9), (-.52, .38, 1.), (-.80, -.03, .4)]
SNOWY = [.84, .72, .54, .34, .29, .33, .38, .44, .48, .62, .88, 1.]
def stone(c, r, snowy):
    k0, k1 = (6, 4) if r > .10 else (5, 3)   # big stones rounder
    U, W = np.meshgrid(np.linspace(0, 2*np.pi, k0 + 1), np.linspace(0, np.pi, k1 + 1), indexing='ij'); d = np.stack([np.sin(W)*np.cos(U), np.cos(W), np.sin(W)*np.sin(U)], -1)
    k = np.array([1.15, .72, .9]); Q = rot('y', rng.uniform(0, 360)); p = (d * (1 + .22*noise(d + c, 1.7, 21))[..., None] * k * r) @ Q.T + c
    first = PARTS['earth']['c']; add('earth', p, (nz(d / k) @ Q.T).reshape(-1, 3), [1, 0, 0, 1.], np.stack([U, W], -1)*r*2, grid_faces(k0, k1), snowy, .2); is_stone.append((first, PARTS['earth']['c']))
is_stone = []
for ch in loops:
    m = len(ch); closed = key(ch[-1][2:4]) == key(ch[0][:2]); pts = [np.array(ch[0][:2])] + [np.array(q[2:4]) for q in ch]; mitre = []
    for k in range(m + 1):
        n0 = np.array(ch[k-1 if k or closed else 0][4:6]); n1 = np.array(ch[k % m if k < m or closed else m - 1][4:6]); v = n0 + n1; l = np.hypot(*v); v = v/l if l > .2 else n1; mitre.append(v / max(v @ n1, .45))
    P, NN = [], []
    for k in range(m):
        a, b = pts[k], pts[k+1]; L = np.hypot(*(b - a)); c = max(int(round(L / (.62 if zone(*((a + b)/2)) == 2 else .42))), 1); nk = np.array(ch[k][4:6])
        for t in np.arange(c) / c:
            w0, w1 = max(1 - t*L/.25, 0), max(1 - (1 - t)*L/.25, 0); P.append(a + (b - a)*t); NN.append(nk*max(1 - w0 - w1, 0) + mitre[k]*w0 + mitre[k+1]*w1)
    P, NN = np.array(P + [pts[-1]]), np.array(NN + [mitre[-1]]); M = len(P)
    if not closed: print('open line:', np.round(pts[0], 1), np.round(pts[-1], 1))
    zs = np.convolve(np.pad([float(zone(*p)) for p in P], 2, mode='edge'), np.ones(5)/5, 'valid'); wild = np.clip(1.15 - zs*.42, .25, 1.); logs = zs > 1.55
    enemy = np.clip(NN[:, 1]*1.4, 0, 1)   # a wall on the enemy's side keeps a low edge: nobody's view or shot changes
    bare = np.array([any(x0 < p[0] - n[0]*.3 < x1 and z0 < p[1] - n[1]*.3 < z1 for x0, x1, z0, z1 in NO_EDGE) for p, n in zip(P, NN)])
    size = np.maximum(np.hypot(*NN.T), 1e-6); v = np.zeros((M, len(ROWS), 3)); snowy = np.zeros((M, len(ROWS))); W = np.stack([P[:, 0], np.zeros(M), P[:, 1]], -1)
    u = np.r_[0, np.cumsum(np.hypot(*np.diff(P, axis=0).T))]; fade = np.ones(M) if closed else np.clip(np.minimum(u, u[-1] - u) / 2.2, 0, 1)   # where a ramp comes up the edge runs out
    top = np.clip((.055 + .17*(1 - enemy)) * (.75 + .65*noise(W, .55, 5) + .45*noise(W, 1.1, 6)) * np.where(logs, .75, 1.05), .03, .08 + .24*(1 - enemy)); top = np.where(bare, .012, top) * fade + .004 - .03*(1 - fade)**2
    for r, (out, y, amp) in enumerate(ROWS):
        q = W + [0, y if r < 7 else .1*(r + 1), 0]; mid = noise(q, 1.4, 2); rough = noise(q, .7, 1)*.5 + mid*.5
        if r < 7:
            o = out + rough*amp*(.15 if r > 2 else .17)*wild; yy = np.full(M, y) + (mid*.05*wild if 0 < r < 6 else 0) + (np.clip(noise(q, 1.3, 9), 0, 1)*.16*wild if r in (1, 2) else 0)
            if r > 2: o = np.where(logs, np.minimum(o, -.03), np.clip(o, -.02, .15))      # behind the logs / at most 15 cm into the trench
            if r == 6: o = np.where(logs, 0., np.minimum(o + .02*mid, .15))
        else:
            o = out*(1 + .35*noise(W, .8, 8)) + mid*.05*wild; o = np.where(bare, np.maximum(o, -.05 - .02*(r + 1)), o) * (.04 + .96*fade)
            if r == 7: o = np.maximum(o, .004)   # the skin goes round the edge of the ground below it, never through it
            yy = np.full(M, -.03) if r == len(ROWS) - 1 else np.minimum(y*top*(1 + .55*noise(q + [0, r*.7, 0], 1.5, 7)), np.where(enemy > .3, .11, .34))
        nn = NN if r < 7 else NN * (np.minimum(size, 1.12) / size)[:, None]   # outside, the corners don't run out into long points
        v[:, r] = np.stack([P[:, 0] + nn[:, 0]*o, yy, P[:, 1] + nn[:, 1]*o], -1)
        snowy[:, r] = np.clip(SNOWY[r] + (.10*(zs - .6) if r < 3 else 0) + (.22*(zs > 1.2) if r > 6 else 0) + noise(q, .9, 12)*.24, 0, 1)
    for e in (0, 1): highest[e] = max(highest[e], v[(enemy > .3) == bool(e)][:, :, 1].max(initial=0))
    n = nz(np.cross(np.gradient(v, axis=0), np.gradient(v, axis=1))); n *= np.sign((n * np.stack([NN[:, 0], np.full(M, .4), NN[:, 1]], -1)[:, None]).sum(-1).mean())
    along = nz(np.stack([-NN[:, 1], np.zeros(M), NN[:, 0]], -1)); ul = np.r_[0, np.cumsum(np.hypot(*np.diff(P, axis=0).T))]
    h = [q[1] if q[1] < 0 else q[1]*.12 for q in ROWS]; vl = np.r_[0, np.cumsum(np.hypot(np.diff([q[0] for q in ROWS]), np.diff(h)))]
    add('earth', v, n.reshape(-1, 3), np.concatenate([np.repeat(along[:, None], len(ROWS), 1).reshape(-1, 3), np.ones((M*len(ROWS), 1))], 1), np.stack(np.meshgrid(ul, -vl, indexing='ij'), -1) / 1.7,
        grid_faces(M - 1, len(ROWS) - 1), (snowy*1.25).ravel(), .12)
    step = np.r_[np.diff(ul), .4] / .3
    for k in range(M):   # stones in the bare walls and on the edge, lumps at the foot, roots near the top
        if logs[k] or bare[k]: continue
        p, nn = np.array([P[k, 0], 0, P[k, 1]]), np.array([NN[k, 0], 0, NN[k, 1]]); chance = lambda c: rng.random() < c*step[k]
        if chance(.11): r = rng.gamma(4, .022) + .03; stone(p + nn*min(.05 - r*.35, .15 - r*1.25) + [0, rng.uniform(-1.2, -.15), 0], r, .10)
        if chance(.06): r = min(rng.gamma(4, .018) + .03, .08 if enemy[k] > .3 else .2); stone(p - nn*rng.uniform(.1, .6) + [0, min(r*.4, .05 + .15*(1 - enemy[k])), 0], r, .7)
        if chance(.10): r = rng.uniform(.03, .075); stone(p + nn*rng.uniform(.15, .42) + [0, ramp(*P[k]) + r*.35, 0], r, rng.uniform(.2, .8))
        if chance(.07):
            t = np.array([-nn[2], 0, nn[0]]); c = p + nn*.05 + [0, rng.uniform(-.38, -.10), 0]
            log('wood', c - nn*.12, c + nn*rng.uniform(.03, .08) + t*rng.uniform(-.3, .3) - [0, rng.uniform(.10, .35), 0], rng.uniform(.006, .014), nn + t*.3, half=False, sides=3, seg=.2, wob=.02, b=.55)

# ===== light: how much sky every corner sees (+ two bounces) =====
col = lambda k: np.concatenate([np.concatenate(PARTS[p][k]) for p in PARTS])
V, N, AL = col('v'), nz(col('n')), col('a'); off = np.cumsum([0] + [PARTS[p]['c'] for p in PARTS]); F = np.concatenate([np.concatenate(PARTS[p]['f']) + off[i] for i, p in enumerate(PARTS)]); nf = len(F)
ground = np.array([[-150, FL, 40], [150, FL, 40], [150, FL, 125], [-150, FL, 125]], float)[[[0, 1, 2], [0, 2, 3]]]
scene = rtcs.EmbreeScene(); TriangleMesh(scene, np.concatenate([V[F], ground]).astype('f4'))
u1 = (np.arange(RAYS) + .5) / RAYS; u2 = (np.arange(RAYS) * .6180339887) % 1; jit = np.random.default_rng(1).random(len(V)); direct = np.zeros(len(V)); bent = np.zeros((len(V), 3)); hits = np.empty((len(V), RAYS), 'i4')
for a in range(0, len(V), 5000):
    b = min(a + 5000, len(V)); n = N[a:b]; r = np.sqrt(u1); ph = 2*np.pi*((u2 + jit[a:b, None]) % 1)
    t = nz(np.cross(n, np.where(np.abs(n[:, :1]) > .8, [[0, 1., 0]], [[1., 0, 0]]))); bt = np.cross(n, t)
    d = (r*np.cos(ph))[..., None]*t[:, None] + (r*np.sin(ph))[..., None]*bt[:, None] + np.sqrt(1 - u1)[None, :, None]*n[:, None]; o = (V[a:b] + n*.012)[:, None] + d*.004
    h = scene.run(np.broadcast_to(o, d.shape).reshape(-1, 3).astype('f4'), d.reshape(-1, 3).astype('f4')).reshape(b - a, RAYS); hits[a:b] = h
    L = np.where(h < 0, 1., np.where(h >= nf, .42, 0.)); direct[a:b] = L.mean(1); bent[a:b] = (L[..., None]*d).sum(1)
E = direct.copy()
for _ in range(2): E = direct + np.where((hits >= 0) & (hits < nf), (E[F].mean(1)*AL)[np.clip(hits, 0, nf - 1)], 0).mean(1)
p = nz(bent + N*.1); p = p / np.abs(p).sum(1, keepdims=True); oct_ = np.where(p[:, 1:2] < 0, (1 - np.abs(p[:, [2, 0]])) * np.where(p[:, [0, 2]] >= 0, 1, -1), p[:, [0, 2]])*.5 + .5

# ===== cut into pieces and save =====
os.makedirs(WORK, exist_ok=True); bright, tang, uvs = col('b'), col('t'), col('uv'); names = []; total = 0
for i, part in enumerate(PARTS):
    a, b = off[i], off[i+1]; f = np.concatenate(PARTS[part]['f']); v = V[a:b]
    fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]); f = np.where(((fn * N[a:b][f].sum(1)).sum(1) > 0)[:, None], f[:, ::-1], f); f = f[np.linalg.norm(fn, axis=1) > 1e-9]
    c = np.concatenate([oct_[a:b], np.clip(bright[a:b]/1.25, 0, 1)[:, None], np.clip(np.sqrt(E[a:b]), 0, 1)[:, None]], 1)
    if part == 'earth':
        c[:, :2] = 0
        for x, y in is_stone: c[x:y, 0] = 1
    mid = v[f].mean(1); piece = np.where(mid[:, 2] > REAR_Z, np.where(mid[:, 0] < 0, 10, 11), np.clip(np.searchsorted(PIECES, mid[:, 0]) - 1, 0, 9))
    for k in range(12):
        g = f[piece == k]; use, inv = np.unique(g, return_inverse=True)
        for name, arr in (('v', v), ('n', N[a:b]), ('t', tang[a:b]), ('uv', uvs[a:b]), ('c', c)): arr[use].astype('f4').tofile(f'{WORK}/{k:02d}_{part}.{name}')
        inv.astype('i4').tofile(f'{WORK}/{k:02d}_{part}.i'); total += len(g); names.append(f'{k:02d} {part} {len(g)}')
print(' | '.join(names)); print('triangles', total, 'corners', len(V), 'posts', len(posts), 'highest edge: enemy side %.2f m, rear side %.2f m' % (highest[1], highest[0]))
