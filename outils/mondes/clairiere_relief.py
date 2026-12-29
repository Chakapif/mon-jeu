"""Le relief et les matières de la clairière de Garlon.

    python3 outils/mondes/clairiere_relief.py        (depuis la racine du projet)

Un creux de neige presque plat, un petit étang gelé, et tout autour un talus de roche trop
raide pour en sortir. Tout se règle ici ; l'étang, les sapins et l'arrivée ont leurs places
dans scripts/bdd/data/mondes/clairiere/lieux.json, à garder en accord avec ce fichier.
"""
import json
import os
import sys

import numpy as np
from scipy.ndimage import gaussian_filter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from images import ecrire_matieres, ecrire_relief  # noqa: E402

DONNEES = "scripts/bdd/data/mondes/clairiere/"
SORTIE = "assets/mondes/clairiere/"
CLAIRIERE = 30.0   # m : le plat s'arrête là
HAUT = 9.0         # m : hauteur du talus
ALEA = np.random.default_rng(1485)  # l'année où Malory fut imprimé

monde = json.load(open(DONNEES + "monde.json"))["terrain"]
lieux = {lieu["id"]: lieu for lieu in json.load(open(DONNEES + "lieux.json"))}
cote = int(monde["cote_m"] / monde["pas_m"]) + 1
axe = np.linspace(-monde["cote_m"] / 2, monde["cote_m"] / 2, cote)
x, z = np.meshgrid(axe, axe)


def bruit(taille_m, force):
    """Des bosses douces, larges de taille_m, hautes de force."""
    b = gaussian_filter(ALEA.standard_normal(x.shape), taille_m / monde["pas_m"] / 2.5, mode="wrap")
    return b / np.abs(b).max() * force


def marche(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


loin = np.hypot(x, z) + bruit(18, 3.0) * marche(22, 32, np.hypot(x, z))
# Un sentier descend du sud, par où l'on arrive.
sentier = np.exp(-(x / 5.0) ** 2) * marche(18, 30, z)
talus = marche(CLAIRIERE, CLAIRIERE + 7.0, loin) * (1 - 0.75 * sentier * (1 - marche(36, 44, z)))
h = bruit(14, 0.35) + bruit(4, 0.06)
h += HAUT * talus + marche(36, 78, loin) * (8 + bruit(22, 6)) + bruit(6, 0.9) * talus
etang = lieux["etang"]
dans_l_etang = np.hypot((x - etang["x"]) / etang["rayon_m"], (z - etang["z"]) / (0.72 * etang["rayon_m"]))
glace = 1 - marche(0.92, 1.05, dans_l_etang)
h = h * marche(0.95, 1.5, dans_l_etang) + -0.25 * (1 - marche(0.95, 1.25, dans_l_etang))
for lieu in lieux.values():  # le portail et le départ : à plat
    if lieu["genre"] in ("depart", "portail"):
        d = np.hypot(x - lieu["x"], z - lieu["z"])
        i = np.unravel_index(np.argmin(d), d.shape)
        h = h + (h[i] - h) * (1 - marche(2.5, 5.0, d))

rien = np.zeros_like(h)
os.makedirs(SORTIE, exist_ok=True)
ecrire_relief(SORTIE + "relief.exr", h)
ecrire_matieres(SORTIE + "matieres.png", rien, talus * 0.25 * marche(0.0, 0.5, bruit(5, 1.0)), rien, glace)
pente = np.degrees(np.arctan(np.hypot(*np.gradient(h, monde["pas_m"]))))
bord = (loin > CLAIRIERE) & (loin < CLAIRIERE + 7) & (sentier < 0.2)
print(f"hauteurs {h.min():.2f} à {h.max():.2f} m ; plat {pente[np.hypot(x, z) < 26].max():.0f}° au plus ;"
      f" talus {np.percentile(pente[bord], 50):.0f}° au milieu, {pente[bord].max():.0f}° au plus")
