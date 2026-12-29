"""La neige vierge de la clairière, tirée de celle de Gnipa (Poly Haven, snow_02, CC0).

    python3 outils/mondes/clairiere_neige.py        (depuis la racine du projet)

L'originale a des brindilles et de petites traces. Ici, on suit Garlon à ses pas : la neige ne
doit porter que les siens. Ce qui dépasse est recouvert par un autre bout de la même image.
"""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, maximum_filter

SOURCE = "assets/lieux/gnipa/"
SORTIE = "assets/lieux/clairiere/"


def lire(nom):
    return np.asarray(Image.open(SOURCE + nom).convert("RGB")).astype(float)


def flou(image, taille):
    return gaussian_filter(image, (taille, taille, 0) if image.ndim == 3 else taille, mode="wrap")


couleur, relief = lire("neige.webp"), lire("neige_relief.webp")
gris = couleur.mean(2)
taches = (flou(gris, 1.5) - flou(gris, 60) < -7) | (np.abs(flou(relief, 3) - relief.mean((0, 1))).max(2) > 14)
masque = np.clip(gaussian_filter(maximum_filter(taches, 21, mode="wrap").astype(float), 7, mode="wrap") * 1.3, 0, 1)
hasard = np.random.default_rng(3)
while masque.mean() > 1e-3:
    essais = [tuple(int(v) for v in hasard.integers(0, len(gris), 2)) for _ in range(300)]
    pas = min(essais, key=lambda d: (masque[::4, ::4] * np.roll(masque, d, (0, 1))[::4, ::4]).sum())
    part = masque[..., None]
    couleur = couleur * (1 - part) + np.roll(couleur, pas, (0, 1)) * part
    relief = relief * (1 - part) + np.roll(relief, pas, (0, 1)) * part
    masque = masque * np.roll(masque, pas, (0, 1))
# Les grandes taches grises s'aplanissent : l'image se répète sans que cela se voie.
couleur -= (flou(couleur, 70) - couleur.mean((0, 1))) * 0.8
for nom, image in (("neige.webp", couleur), ("neige_relief.webp", relief)):
    Image.fromarray(np.clip(image, 0, 255).astype("uint8")).save(SORTIE + nom, quality=88)
