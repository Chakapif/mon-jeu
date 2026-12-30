#!/usr/bin/env python3
"""Le parvis antique (toute la dalle, sans répétition) et le relief des grands blocs fendus."""
import sys, os
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, distance_transform_edt
sys.argv = [sys.argv[0], sys.argv[1]]
S = sys.argv[1]
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "textures.py")).read().split("# --- 1.")[0]
exec(src)                                                    # bruit(), cellules(), semis(), N = 1024

def ecrire_n(nom, *canaux):
    img = np.stack([np.clip(c * 255 + 0.5, 0, 255).astype(np.uint8) for c in canaux], -1)
    Image.fromarray(img, "RGBA").save(f"{S}/{nom}.png")

def normales(h, metres_par_point, enroule):
    """Pente d'une hauteur en mètres : canaux x et z, de 0 à 1."""
    m = "wrap" if enroule else "edge"
    p = np.pad(h, 1, mode=m)
    gx = (p[1:-1, 2:] - p[1:-1, :-2]) / (2 * metres_par_point); gz = (p[2:, 1:-1] - p[:-2, 1:-1]) / (2 * metres_par_point)
    l = np.sqrt(gx**2 + gz**2 + 1)
    return -gx / l * 0.5 + 0.5, -gz / l * 0.5 + 0.5

# --- Blocs fendus : le relief du carreau de 14 m
T = 14.0
im = np.asarray(Image.open(f"{S}/fissures.png")).astype(float) / 255
grand, petit = im[..., 0] * 0.8, im[..., 1] * 0.4
r = np.random.default_rng(41)
penche = r.normal(0, 0.035, (16, 2)); px, py = np.meshgrid((np.arange(N) + .5) / N * T, (np.arange(N) + .5) / N * T)
# le même découpage que textures.py
wx = (bruit(N, 5, 4, 0.55, 1) - 0.5) * 0.16; wy = (bruit(N, 5, 4, 0.55, 2) - 0.5) * 0.16
_, idg = cellules(semis(4, 0.42, 3), x + wx, y + wy)
h = 0.22 * (1 - np.exp(-grand / 0.16)) + 0.05 * (1 - np.exp(-petit / 0.05)) + 0.16 * bruit(N, 6, 5, 0.52, 43)
h += r.uniform(-.0, .0)
nx, nz = normales(gaussian_filter(h, 0.8, mode="wrap"), T / N, True)
nx = np.clip(nx + penche[idg, 0] * 0.5, 0, 1); nz = np.clip(nz + penche[idg, 1] * 0.5, 0, 1)
ecrire_n("fissures_relief", nx, nz, (h - h.min()) / (h.max() - h.min()), np.ones_like(h))

# --- Parvis : 52 m, 2048 points
M = 2048; L = 52.0; pas = L / M
yy, xx = (np.mgrid[0:M, 0:M] + 0.5) * pas - L / 2
def grand_bruit(octaves, base, persist, graine):
    return bruit(M, octaves, base, persist, graine)
gx = (grand_bruit(5, 26, .55, 51) - .5) * 0.34; gy = (grand_bruit(5, 26, .55, 52) - .5) * 0.34   # bords usés
R = np.hypot(xx + gx, yy + gy); A = np.arctan2(yy + gy, xx + gx)
r = np.random.default_rng(53)
bords_r = [0, 2.3, 3.6, 5.6, 7.8, 9.0, 11.4, 13.4, 15.8, 17.9, 19.3, 21.6, 23.6, 26.5, 40]
FRISES = {4, 9}                                               # anneaux gravés
joint = np.full((M, M), 9.0); numero = np.zeros((M, M), int); k = 0
for i in range(len(bords_r) - 1):
    a, b = bords_r[i], bords_r[i + 1]
    ici = (R >= a) & (R < b); milieu = (a + b) / 2
    d = np.minimum(R - a if a > 0 else np.full_like(R, 9.0), b - R)
    if i == 0:
        joint[ici] = d[ici]; numero[ici] = 0; k = 1; continue
    n = max(5, int(round(2 * np.pi * milieu / r.uniform(2.1, 3.1)))) if i not in FRISES else int(round(2 * np.pi * milieu / 3.4))
    c = np.sort((np.arange(n) + r.uniform(-.27, .27, n) * (0.4 if i in FRISES else 1)) / n) * 2 * np.pi - np.pi + r.uniform(0, 1)
    aa = (A - c[0]) % (2 * np.pi); cc = np.append((c - c[0]) % (2 * np.pi), 2 * np.pi)
    j = np.clip(np.searchsorted(cc, aa, side="right") - 1, 0, n - 1)
    da = np.minimum(aa - cc[j], cc[j + 1] - aa) * R
    # une pierre sur trois est cassée en deux
    joint[ici] = np.minimum(d, da)[ici]; numero[ici] = (k + j)[ici]; k += n
# fractures : de grandes cassures qui ignorent les pierres
q = np.stack([(xx / L + .5), (yy / L + .5)])
wx = (grand_bruit(6, 8, .55, 61) - .5) * 0.10; wy = (grand_bruit(6, 8, .55, 62) - .5) * 0.10
sem = semis(8, .46, 63)
frac, idf = cellules(sem, q[0] + wx, q[1] + wy); frac *= L
garde = grand_bruit(3, 5, .5, 64); frac = frac + np.clip(garde - .46, 0, 1) * 6.0       # elles s'arrêtent en route
# gravures : des signes inventés, faits de quelques traits
im = Image.new("L", (M, M), 0); dr = ImageDraw.Draw(im)
def pt(ra, an): return ((ra * np.cos(an) + L / 2) / pas, (ra * np.sin(an) + L / 2) / pas)
for i in FRISES:
    a, b = bords_r[i], bords_r[i + 1]; e = b - a
    for ra in (a + e * .13, b - e * .13):
        dr.line([pt(ra, t) for t in np.linspace(0, 2 * np.pi, 900)], fill=255, width=2)
    n = int(2 * np.pi * (a + b) / 2 / 0.95)
    for s in range(n):
        if r.random() < .12: continue
        an = 2 * np.pi * s / n; la = 0.26 / ((a + b) / 2)
        g = [(a + e * .26, an - la), (a + e * .26, an + la), ((a + b) / 2, an - la), ((a + b) / 2, an + la), (b - e * .26, an - la), (b - e * .26, an + la), (a + e * .26, an), (b - e * .26, an)]
        dr.line([pt(*g[6]), pt(*g[7])], fill=255, width=3)
        for _ in range(r.integers(1, 4)):
            u, v = r.choice(8, 2, replace=False); dr.line([pt(*g[u]), pt(*g[v])], fill=255, width=3)
for ra in (0.75, 1.55, 1.75): dr.line([pt(ra, t) for t in np.linspace(.3, 2 * np.pi - .5, 200)], fill=255, width=3)
for t in range(9): dr.line([pt(.75, t * 2 * np.pi / 9), pt(1.55, (t + .5) * 2 * np.pi / 9)], fill=255, width=3)
grave = np.asarray(im).astype(float) / 255
grave = gaussian_filter(grave, .8) * np.clip(1.25 - 1.1 * grand_bruit(4, 20, .5, 65), 0, 1)      # usées par endroits
usure = grand_bruit(6, 40, .55, 66); doux = grand_bruit(4, 6, .5, 67)
niv = r.uniform(0, 1, k)[numero]; niv[numero == 0] = .5
pen = r.normal(0, .022, (k, 2))
pen[numero.max() if False else 0] = 0
bis = 1 - np.exp(-np.clip(joint - .035, 0, None) / .07)
h = .10 * bis + .05 * (1 - np.exp(-frac / .07)) + .045 * usure + .05 * niv - .05 * grave
nx, nz = normales(gaussian_filter(h, .7), pas, False)
nx = np.clip(nx + pen[numero, 0], 0, 1); nz = np.clip(nz + pen[numero, 1], 0, 1)
creux = np.clip((h - gaussian_filter(h, 9)) * 9 + .75, 0, 1)
ecrire_n("parvis_relief", nx, nz, creux, niv)
ecrire_n("parvis", joint / .4, frac / .8, grave, doux)
