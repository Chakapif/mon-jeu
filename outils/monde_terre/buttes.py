"""Les buttes de grès à l'horizon du désert : assets/boss_final/terre/buttes.glb, gres.webp et gres_relief.webp.

    python3 outils/monde_terre/buttes.py <sources> assets/boss_final/terre [vue.jpg]

<sources> : cliff_side_diff, _nor_gl et _ao _1k.jpg (« Cliff Side », Poly Haven, CC0).
Trois mailles, Butte0 à Butte2 : une table, un éperon et deux aiguilles, sur leur éboulis.
Il faut numpy, scipy et Pillow.
"""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "monde"))
from roches import blocs, bruit, enregistrer, facettes, vue  # noqa: E402


def butte(nom, haut, large, long, graine, cotes, tours=()):
    """Une falaise en bancs, plate au sommet. tours : [x, z, rayon, part de la hauteur] détachées."""
    u = np.linspace(-1, 1, cotes)
    X, Z = [v.ravel() for v in np.meshgrid(u * long * 1.5, u * large * 1.9)]
    q = np.stack([X, np.zeros_like(X), Z], 1)
    onde = bruit(q * 0.045, graine, 3)
    detail = bruit(q * 0.16, graine + 1, 3)
    dehors = np.hypot(X / long, Z / large) - 1 + 0.26 * onde + 0.10 * detail       # < 0 : dans la butte
    somme = np.full(len(X), 1.0) + 0.05 * onde
    for x, z, r, part in tours:
        d = (np.hypot(X - x, Z - z) / r - 1) * 0.55 + 0.10 * detail + 0.05 * onde
        somme = np.where(d < dehors, part, somme)
        dehors = np.minimum(dehors, d)
    falaise = np.clip(-dehors / 0.16, 0, 1)
    # Les bancs durs avancent, les tendres reculent.
    bancs = np.floor(falaise * 4.999) / 5 + 0.2 * np.clip((falaise * 5 % 1) * 3.0, 0, 1)
    eboulis = 0.34 * np.clip(1 - dehors / 0.62, 0, 1) ** 1.7
    y = np.where(dehors < 0, 0.34 + (somme - 0.34) * (0.25 * falaise + 0.75 * bancs), eboulis) * haut
    p = np.stack([X, y, Z], 1)
    h, _ = blocs(p, (3.0, 5.0, 3.0), graine + 5)
    y += (h - 0.5) * 2.0 * np.clip(y / haut * 3, 0, 1)
    p = np.stack([X, y - 1.0, Z], 1)
    tri = []
    for i in range(cotes - 1):
        for j in range(cotes - 1):
            a, b, w, x = i * cotes + j, i * cotes + j + 1, (i + 1) * cotes + j, (i + 1) * cotes + j + 1
            if max(y[a], y[b], y[w], y[x]) > 0.4:
                tri += [[a, w, x], [a, x, b]] if abs(y[a] - y[x]) < abs(y[b] - y[w]) else [[a, w, b], [b, w, x]]
    tri = np.array(tri)
    return (nom, *facettes(p, tri), np.repeat(np.clip(0.35 + 0.65 * h[tri[:, 0]], 0, 1), 3))


source, sortie = sys.argv[1:3]
lire = lambda nom: np.asarray(Image.open(f"{source}/cliff_side_{nom}_1k.jpg").convert("RGB")).astype(float) / 255
couleur = lire("diff") * lire("ao") ** 1.3
gris = couleur.mean(2, keepdims=True)
couleur = np.clip((gris + (couleur - gris) * 0.42) * 1.15, 0, 1)      # le même grès, délavé
Image.fromarray((couleur * 255).astype("u1")).save(f"{sortie}/gres.webp", quality=86)
Image.fromarray((lire("nor_gl") * 255).astype("u1")).save(f"{sortie}/gres_relief.webp", quality=90)
mailles = [
    butte("Butte0", 46, 34, 58, 5, 54),
    butte("Butte1", 62, 26, 34, 25, 48, [(36, 6, 8, 0.86)]),
    butte("Butte2", 40, 12, 14, 45, 44, [(-12, 7, 4.5, 0.72), (12, -8, 5, 1.12)]),
]
enregistrer(f"{sortie}/buttes.glb", mailles)
if len(sys.argv) > 3:
    vue(sys.argv[3], mailles)
