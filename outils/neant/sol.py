"""Dessine le sol du Néant, dans assets/boss_final/neant :

  sol.webp                 52 m, qui se répètent sans couture : une pierre de cendre en strates,
                           rongée. Une dalle plus grande a plus de miettes, pas de plus grosses.
                           Rouge : la distance au joint des miettes ; vert : un hasard par
                           miette ; bleu : les arêtes ; transparence : l'étage de la strate
  sol_relief.webp          rouge et vert : les pentes ; bleu : un nuage ; transparence : un grain
  sable.webp, sable_relief.webp    le grain de la pierre, vu de près

    python3 outils/neant/sol.py <moon_meteor_02> assets/boss_final/neant

<moon_meteor_02> : le dossier de https://polyhaven.com/a/moon_meteor_02 (CC0), avec
Diffuse.jpg et nor_gl.jpg. Il faut numpy, scipy et Pillow. Environ une minute.
"""
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

from bruits import bruit, cellules, octets, semis

PHOTO, SORTIE = sys.argv[1], sys.argv[2]
POINTS, COTE = 2048, 52.0
STRATES = 13
MIETTES = 96                    # par côté : une miette fait à peu près 50 cm


def lisse(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ecrire(nom, *couches):
    image = Image.fromarray(octets(np.stack(couches, -1)), "RGBA")
    image.save(f"{SORTIE}/{nom}.webp", lossless=True, quality=80, method=6, exact=True)


def pentes(hauteur):
    """La normale, à plat : deux nombres de 0 à 1."""
    p, pas = np.pad(hauteur, 1, mode="wrap"), 2 * COTE / POINTS
    gx, gz = (p[1:-1, 2:] - p[1:-1, :-2]) / pas, (p[2:, 1:-1] - p[:-2, 1:-1]) / pas
    longueur = np.sqrt(gx ** 2 + gz ** 2 + 1)
    return -gx / longueur * 0.5 + 0.5, -gz / longueur * 0.5 + 0.5


v, u = (np.mgrid[0:POINTS, 0:POINTS] + 0.5) / POINTS
nuage, grain, fin = (bruit(POINTS, *r) for r in ((6, 4, .52, 111), (6, 9, .55, 112), (5, 24, .55, 113)))
marches = (nuage * .75 + grain * .25) * STRATES
bas = np.floor(marches)
part = marches - bas
etage = (bas + lisse(.0, .16, part) + .25 * part) / STRATES       # la contremarche, puis le plat
joint, numero = cellules(semis(MIETTES, .48, 115), u + (grain - .5) * .02, v + (nuage - .5) * .02)
large, _ = cellules(semis(17, .47, 116), u + (grain - .5) * .05, v + (fin - .5) * .03)
fente = np.exp(-(large * COTE / .05) ** 2) * lisse(.40, .62, fin * .5 + nuage * .5)
nx, nz = pentes(gaussian_filter(1.5 * etage + .06 * fin - .10 * fente + .02 * grain, .8, mode="wrap"))
hasard = np.random.default_rng(8).uniform(0, 1, MIETTES ** 2)[numero]
aretes = np.clip(np.exp(-(part / .10) ** 2) * .7 + fente, 0, 1)
ecrire("sol", np.clip(joint * COTE / .30, 0, 1), hasard, aretes, (bas * .37) % 1)
ecrire("sol_relief", nx, nz, grain, fin)
for source, nom in (("Diffuse", "sable"), ("nor_gl", "sable_relief")):
    photo = Image.open(f"{PHOTO}/{source}.jpg").convert("RGB").resize((1024, 1024), Image.LANCZOS)
    photo.save(f"{SORTIE}/{nom}.webp", quality=96, method=6)
