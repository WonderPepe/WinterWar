"""L5: the dug earth of the trench walls (dark sandy soil with stones and lumps, like in the owner's photo SA-kuva a_123).
    python3 tools/trench/make_earth.py      -> assets/textures/trench_earth.png + trench_earth_normal.png (repeat every 1.7 m)"""
import cv2, numpy as np
N = 1024; rng = np.random.default_rng(39)
def noise(s, seed):
    n = np.random.default_rng(seed).normal(size=(N, N)).astype('f4'); k = int(s*4) + 2
    n = cv2.GaussianBlur(cv2.copyMakeBorder(n, k, k, k, k, cv2.BORDER_WRAP), (0, 0), s)[k:-k, k:-k]
    return n / n.std()
def blob(dst, cx, cy, r, ang, asp, height, sharp):
    R = int(r*1.6) + 2; ys = np.arange(int(cy) - R, int(cy) + R); xs = np.arange(int(cx) - R, int(cx) + R)
    X, Y = np.meshgrid(xs - cx, ys - cy); c, s = np.cos(ang), np.sin(ang); u = (X*c + Y*s) / r; v = (-X*s + Y*c) / (r*asp)
    a = np.arctan2(v, u); d = np.hypot(u, v) * (1 + .12*np.cos(3*a + cx) + .08*np.cos(5*a + cy))
    ix = np.ix_(ys % N, xs % N); dst[ix] = np.maximum(dst[ix], np.clip(1 - d**sharp, 0, 1) * height)
soil = noise(60, 1)*.55 + noise(22, 2)*.45 + noise(8, 3)*.38 + noise(3, 4)*.28 + noise(1.2, 5)*.20
lumps = np.zeros((N, N), 'f4'); stones = np.zeros((N, N), 'f4')
for k in range(1500): blob(lumps, *rng.uniform(0, N, 2), rng.gamma(2.2, 3.6) + 3, rng.uniform(0, 3.1), rng.uniform(.6, 1), rng.uniform(.35, 1.), 2.2)
for k in range(46): blob(stones, *rng.uniform(0, N, 2), rng.gamma(2.5, 5) + 7, rng.uniform(0, 3.1), rng.uniform(.55, .95), rng.uniform(.6, 1.), 4)
t = np.clip(soil*.42 + lumps*.55 - .35 + noise(90, 8)*.25, -2, 2)
C = np.array([[.115, .102, .090], [.185, .163, .142], [.250, .222, .193], [.325, .290, .252], [.41, .372, .325]])
col = np.stack([np.interp(t, [-2, -.7, 0, .8, 2], C[:, k]) for k in range(3)], -1)
s = np.clip(np.clip(stones*3, 0, 1) * (.8 + .1*noise(4, 9)), 0, 1)[..., None]
grey = np.array([.40, .39, .38]) * (1 + .16*noise(30, 10)[..., None]) * (1 + .12*noise(1.5, 11)[..., None])
cv2.imwrite('assets/textures/trench_earth.png', (np.clip((col*(1 - s) + grey*s) * 1.25, 0, 1)[..., ::-1] * 255).astype('u1'))
h = cv2.copyMakeBorder(cv2.GaussianBlur(soil*.55 + lumps*1.5 + stones*2.0, (0, 0), 1.3).astype('f4'), 4, 4, 4, 4, cv2.BORDER_WRAP)
n = np.stack([-(cv2.Sobel(h, cv2.CV_32F, 1, 0)/8*3.6)[4:-4, 4:-4], -(cv2.Sobel(h, cv2.CV_32F, 0, 1)/8*3.6)[4:-4, 4:-4], np.ones((N, N), 'f4')], -1)
n = cv2.resize(n / np.linalg.norm(n, axis=-1, keepdims=True), (512, 512), interpolation=cv2.INTER_AREA)
cv2.imwrite('assets/textures/trench_earth_normal.png', ((n*.5 + .5)[..., ::-1] * 255).astype('u1'))
print('ok')
