"""Les buttes de grès à l'horizon du désert : assets/boss_final/terre/buttes.glb, gres.webp et gres_relief.webp.

    python3 outils/monde_terre/buttes.py <sources> assets/boss_final/terre [vue.jpg]

<sources> : cliff_side_diff, _nor_gl et _ao _1k.jpg (« Cliff Side », Poly Haven, CC0).
Trois mailles, Butte0 à Butte2 : une table, un éperon et des aiguilles, sur leur éboulis.
Il faut numpy, scipy et Pillow.
"""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "monde"))
from roches import blocs, bruit, enregistrer, facettes, vue  # noqa: E402


def corps(centre, haut, long, large, graine, cotes, pied=0.34):
    """Un bloc de grès : un éboulis, une falaise en bancs fendue de cheminées, un sommet plat."""
    h = np.random.default_rng(graine)
    tour = np.linspace(0, 2 * np.pi, cotes, endpoint=False)
    sens = np.stack([np.cos(tour), np.zeros(cotes), np.sin(tour)], 1)
    # Le plan : un contour irrégulier, puis les cheminées, plus profondes que larges.
    rayon = 1 / np.sqrt((np.cos(tour) / long) ** 2 + (np.sin(tour) / large) ** 2)
    rayon *= 1 + 0.20 * bruit(sens * 1.7, graine, 3)
    ici = sens * rayon[:, None]
    fente = np.abs(bruit(ici * 0.22, graine + 1, 2))
    rayon -= 0.16 * min(long, large) * np.clip(1 - fente / 0.16, 0, 1) ** 1.5
    # Le sommet : presque plat, penché, avec un ou deux grands pans tombés.
    pan, _ = blocs(ici, (17.0, 17.0, 17.0), graine + 2)
    cime = haut * (1 - 0.09 * np.clip((pan - 0.75) / 0.05, 0, 1) - 0.05 * (1 + bruit(sens * 0.8, graine + 8, 2)) - 0.012 * h.random(cotes))
    anneaux = []
    talus = haut * pied * (1 + 0.22 * bruit(ici * 0.12, graine + 3, 3))
    for part in (0.0, 0.2, 0.4, 0.6, 0.8, 1.0):                          # l'éboulis, raviné
        y = talus * part
        ravine = 2.6 * bruit(np.column_stack([ici[:, 0], y * 0.6, ici[:, 2]]) * 0.16, graine + 4, 3)
        anneaux.append((rayon + (talus - y) * 1.45 + ravine * (1.15 - part) + 0.5, y))
    bancs = np.sort(h.uniform(0.04, 0.96, 6))
    etages = np.sort(np.concatenate([[0.0, 1.0], bancs - 0.012, bancs + 0.012]))
    sortie_du_banc = 0.0
    for k, part in enumerate(etages):                           # les bancs : durs, tendres
        if k % 2 == 0:
            sortie_du_banc = h.uniform(-0.045, 0.045) * min(long, large)
        y = np.clip(haut * (pied * 0.8 + (1 - pied * 0.8) * part), talus, cime)  # à plat, d'un bout à l'autre
        bosse = 0.05 * min(long, large) * bruit(np.column_stack([ici[:, 0] * 0.2, y * 0.10, ici[:, 2] * 0.2]), graine + 6, 3)
        anneaux.append((rayon * (1 - (0.09 + 0.9 / min(long, large)) * part) + sortie_du_banc + bosse, y))
    dernier = anneaux[-1][0]
    for part in (0.82, 0.45, 0.0):                              # le dessus
        relief = 0.015 * haut * bruit(sens * dernier[:, None] * part * 0.2 + graine, graine + 7, 2)
        anneaux.append((dernier * part, cime * part + cime.mean() * (1 - part) + relief))
    p = np.concatenate([np.stack([np.cos(tour) * r + centre[0], np.zeros(cotes) + y - 1.0, np.sin(tour) * r + centre[1]], 1) for r, y in anneaux])
    tri = []
    for k in range(len(anneaux) - 1):
        for i in range(cotes):
            a, b = k * cotes + i, k * cotes + (i + 1) % cotes
            tri += [[a, a + cotes, b], [b, a + cotes, b + cotes]]
    return p, np.array(tri)


def butte(nom, *blocs_de_gres):
    sommets, normales = [], []
    for fiche in blocs_de_gres:
        p, n = facettes(*corps(*fiche))
        sommets.append(p)
        normales.append(n)
    p = np.concatenate(sommets)
    return (nom, p, np.concatenate(normales), np.full(len(p), 0.7))


source, sortie = sys.argv[1:3]
lire = lambda nom: np.asarray(Image.open(f"{source}/cliff_side_{nom}_1k.jpg").convert("RGB")).astype(float) / 255
couleur = lire("diff") * lire("ao") ** 1.3
gris = couleur.mean(2, keepdims=True)
couleur = np.clip((gris + (couleur - gris) * 0.42) * 1.15, 0, 1)      # le même grès, délavé
Image.fromarray((couleur * 255).astype("u1")).save(f"{sortie}/gres.webp", quality=86)
Image.fromarray((lire("nor_gl") * 255).astype("u1")).save(f"{sortie}/gres_relief.webp", quality=90)
mailles = [
    butte("Butte0", ((0, 0), 44, 60, 30, 5, 110), ((74, 14), 30, 13, 10, 11, 48, 0.42)),
    butte("Butte1", ((0, 0), 62, 30, 22, 25, 84), ((42, 8), 52, 6.5, 5.5, 31, 36, 0.4)),
    butte("Butte2", ((0, 0), 46, 8, 6.5, 45, 44, 0.4), ((-18, 7), 32, 5, 4.5, 52, 34, 0.45), ((22, -9), 27, 11, 8, 58, 44, 0.42)),
]
enregistrer(f"{sortie}/buttes.glb", mailles)
if len(sys.argv) > 3:
    vue(sys.argv[3], mailles)
