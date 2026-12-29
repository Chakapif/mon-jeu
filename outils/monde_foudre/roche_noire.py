"""La roche des pics : assets/boss_final/foudre/roche_noire.webp et roche_noire_relief.webp.

    python3 outils/monde_foudre/roche_noire.py <sources> assets/boss_final/foudre

<sources> : dark_rock_02_diff, _nor_gl et _ao _1k.jpg (« Dark Rock 02 », Poly Haven, CC0).
La couleur est ramenée au gris de la pierre des portes, ses creux assombris. Il faut Pillow et numpy.
"""
import sys

import numpy as np
from PIL import Image

source, sortie = sys.argv[1:3]
lire = lambda nom: np.asarray(Image.open(f"{source}/dark_rock_02_{nom}_1k.jpg").convert("RGB")).astype(float) / 255
couleur = lire("diff") * lire("ao") ** 1.4
gris = couleur.mean(2, keepdims=True)
couleur = gris + (couleur - gris) * 0.35                    # presque plus de brun
couleur = np.clip(couleur / couleur.mean() * 0.36, 0, 1)
Image.fromarray((couleur * 255).astype("u1")).save(f"{sortie}/roche_noire.webp", quality=88)
Image.fromarray((lire("nor_gl") * 255).astype("u1")).save(f"{sortie}/roche_noire_relief.webp", quality=92)
