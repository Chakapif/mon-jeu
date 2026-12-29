"""Les fissures où court la foudre : assets/boss_final/foudre/fissures.webp, qui se répète sans couture.

    python3 outils/monde_foudre/fissures.py assets/boss_final/foudre/fissures.webp

Des étoiles de cassures qui se ramifient, comme la foudre en laisse dans la pierre.
Rouge : 1 au fond de la fissure, 0 à côté. Vert : le chemin parcouru depuis le point frappé,
pour que le courant en parte. Bleu : un tirage par étoile. Il faut numpy, scipy et Pillow.
"""
import sys

import numpy as np
from PIL import Image
from scipy.spatial import cKDTree

N = 1024
LONG = 620.0  # le plus long chemin, en pixels
hasard = np.random.default_rng(23)
points = []  # x, y, chemin, tirage, demi-largeur


def cassure(x, y, angle, reste, large, chemin, tirage):
    cap = angle
    while reste > 0:
        pas = hasard.uniform(9, 30)
        cap = angle + hasard.normal(0, 0.42)
        for t in np.arange(0, pas, 0.7):
            points.append((x + np.cos(cap) * t, y + np.sin(cap) * t, chemin + t, tirage, large * min(1, (reste - t) / 90 + 0.35)))
        x, y = x + np.cos(cap) * pas, y + np.sin(cap) * pas
        chemin, reste = chemin + pas, reste - pas
        angle += hasard.normal(0, 0.10)
        if large > 2.2 and reste > 40 and hasard.random() < 0.30:
            cote = hasard.choice([-1, 1])
            cassure(x, y, angle + cote * hasard.uniform(0.45, 1.0), reste * hasard.uniform(0.35, 0.7), large * 0.62, chemin, tirage)


frappes = [(150, 170), (660, 90), (890, 470), (430, 520), (120, 760), (690, 850)]
for x, y in frappes:
    tirage, depart = hasard.random(), hasard.uniform(0, 6.28)
    bras = hasard.integers(4, 6)
    for b in range(bras):
        cassure(x, y, depart + b * 6.283 / bras + hasard.normal(0, 0.25), hasard.uniform(190, 420), 6.5, 0.0, tirage)

p = np.array(points)
y, x = np.mgrid[0:N, 0:N]
d, i = cKDTree(p[:, :2] % N, boxsize=N).query(np.stack([x.ravel(), y.ravel()], 1).astype(float), k=4)
fond = np.clip(1 - d / p[i, 4], 0, 1).max(1)
image = np.stack([fond, np.clip(p[i[:, 0], 2] / LONG, 0, 1), p[i[:, 0], 3]], 1).reshape(N, N, 3)
Image.fromarray((image * 255).round().astype("u1")).save(sys.argv[1], quality=92, method=6)
