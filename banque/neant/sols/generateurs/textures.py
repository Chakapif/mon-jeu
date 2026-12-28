#!/usr/bin/env python3
"""Textures répétables des essais de dalle : fissures, éclats, encre."""
import sys
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter
N = 1024
S = sys.argv[1]
rng = np.random.default_rng(11)

def bruit(n, octaves, base, persist=0.5, graine=0):
    """Bruit fractal répétable, de 0 à 1."""
    r = np.random.default_rng(graine)
    total = np.zeros((n, n)); amp = 1.0
    y, x = np.mgrid[0:n, 0:n] / n
    for o in range(octaves):
        p = base * 2 ** o
        g = r.uniform(0, 2 * np.pi, (p, p))
        gx, gy = np.cos(g), np.sin(g)
        fx, fy = x * p, y * p
        ix, iy = fx.astype(int), fy.astype(int)
        dx, dy = fx - ix, fy - iy
        u = dx**3 * (dx * (dx * 6 - 15) + 10); v = dy**3 * (dy * (dy * 6 - 15) + 10)
        def c(ax, ay):
            jx, jy = (ix + ax) % p, (iy + ay) % p
            return gx[jy, jx] * (dx - ax) + gy[jy, jx] * (dy - ay)
        h = (c(0, 0) * (1 - u) + c(1, 0) * u) * (1 - v) + (c(0, 1) * (1 - u) + c(1, 1) * u) * v
        total += amp * h; amp *= persist
    total -= total.min(); return total / total.max()

def cellules(points, qx, qy):
    """Distance au bord le plus proche et numéro de cellule (domaine 0..1 répété)."""
    k = len(points)
    tous = np.concatenate([points + [i, j] for i in (-1, 0, 1) for j in (-1, 0, 1)])
    arbre = cKDTree(tous)
    q = np.stack([qx.ravel(), qy.ravel()], 1)
    d, idx = arbre.query(q, k=7)
    a = tous[idx[:, 0]]
    bord = np.full(len(q), 9.0)
    for i in range(1, 7):
        b = tous[idx[:, i]]
        ab = b - a; l = np.linalg.norm(ab, axis=1)
        bord = np.minimum(bord, ((a + b) / 2 - q)[:, 0] * ab[:, 0] / l + ((a + b) / 2 - q)[:, 1] * ab[:, 1] / l)
    return bord.reshape(qx.shape), (idx[:, 0] % k).reshape(qx.shape)

def semis(n, jeu, graine):
    r = np.random.default_rng(graine)
    y, x = np.mgrid[0:n, 0:n]
    return ((np.stack([x, y], -1) + 0.5 + r.uniform(-jeu, jeu, (n, n, 2))) / n).reshape(-1, 2) % 1.0

y, x = (np.mgrid[0:N, 0:N] + 0.5) / N

def ecrire(nom, *canaux):
    img = np.stack([np.clip(c * 255 + 0.5, 0, 255).astype(np.uint8) for c in canaux], -1)
    Image.fromarray(img, "RGBA" if len(canaux) == 4 else "RGB").save(f"{S}/{nom}.png")

# --- 1. Fissures (carreau de 14 m) : grandes et petites, hauteur, bruit doux
T = 14.0
wx = (bruit(N, 5, 4, 0.55, 1) - 0.5) * 0.16; wy = (bruit(N, 5, 4, 0.55, 2) - 0.5) * 0.16
grand, idg = cellules(semis(4, 0.42, 3), x + wx, y + wy)
wx2 = (bruit(N, 5, 8, 0.6, 4) - 0.5) * 0.05; wy2 = (bruit(N, 5, 8, 0.6, 5) - 0.5) * 0.05
petit, idp = cellules(semis(11, 0.45, 6), x + wx * 0.6 + wx2, y + wy * 0.6 + wy2)
niveau = np.random.default_rng(7).uniform(0, 1, idp.max() + 1)[idp] * 0.5 + np.random.default_rng(8).uniform(0, 1, 16)[idg] * 0.5
ecrire("fissures", grand * T / 0.8, petit * T / 0.4, niveau, bruit(N, 4, 3, 0.5, 9))

# --- 2. Éclats (carreau de 12 m) : bord, penchant (x, z), numéro au hasard
T = 12.0
pts = semis(5, 0.48, 21)
r = np.random.default_rng(22)
petits = np.concatenate([p + r.normal(0, 0.055, (r.integers(2, 6), 2)) for p in pts[r.permutation(len(pts))[:9]]]) % 1.0
pts = np.concatenate([pts, petits])
bord, ide = cellules(pts, x, y)
k = len(pts)
px = r.uniform(0, 1, k)[ide]; pz = r.uniform(0, 1, k)[ide]
ecrire("eclats", bord * T / 0.8, px, pz, r.uniform(0, 1, k)[ide])

# --- 3. Encre : filaments et volutes
b1 = bruit(N, 6, 4, 0.55, 31); b2 = bruit(N, 6, 4, 0.55, 32)
def lire(img, qx, qy):
    return img[(qy * N).astype(int) % N, (qx * N).astype(int) % N]
v1 = lire(bruit(N, 6, 5, 0.5, 33), x + (b1 - .5) * .5, y + (b2 - .5) * .5)
v2 = lire(bruit(N, 5, 7, 0.5, 34), x + (b2 - .5) * .35, y + (b1 - .5) * .35)
crete = 1 - np.abs(v1 - np.median(v1)) * 7; crete = np.clip(crete, 0, 1) ** 1.5
crete2 = 1 - np.abs(v2 - np.median(v2)) * 9; crete2 = np.clip(crete2, 0, 1) ** 2
ecrire("encre", gaussian_filter(crete, 1.0, mode="wrap"), gaussian_filter(crete2, .7, mode="wrap"), gaussian_filter(v1, 3, mode="wrap"), b1)
