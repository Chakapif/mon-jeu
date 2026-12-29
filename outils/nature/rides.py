#!/usr/bin/env python3
"""Fait l'image des rides du vent sur l'eau (assets/nature/rides.png), qui se répète sans couture.

    python3 outils/nature/rides.py assets/nature/rides.png

Rouge et vert : la pente de l'eau (0,5 = plat). Bleu : sa hauteur, lue en grand pour les risées.
Calculée dans les fréquences : seulement des rides courtes, plus fortes dans le sens du vent,
aucune houle. Demande numpy et Pillow.
"""
import sys

import numpy as np
from PIL import Image

COTE = 256
VENT = np.array([0.86, 0.51])
hasard = np.random.default_rng(5)
k = np.fft.fftfreq(COTE) * COTE  # nombre de rides dans l'image
kx, ky = np.meshgrid(k, k)
norme = np.hypot(kx, ky)
norme[0, 0] = 1.0
sens = (kx * VENT[0] + ky * VENT[1]) / norme
force = norme ** -1.55 * np.exp(-((3.5 / norme) ** 4)) * np.exp(-((norme / 62.0) ** 2)) * (0.22 + 0.78 * sens**2)
force[0, 0] = 0.0
bruit = np.fft.fft2(hasard.standard_normal((COTE, COTE)))
onde = bruit * force
hauteur = np.fft.ifft2(onde).real
pente_x, pente_y = (np.fft.ifft2(onde * 1j * n).real for n in (kx, ky))
# Crêtes un peu pincées, creux larges : une ride de vent n'est pas une sinusoïde.
hauteur /= hauteur.std()
pince = 1.0 + 0.35 * np.clip(hauteur, -1.5, 2.0)
echelle = 0.5 / (3.2 * np.hypot(pente_x, pente_y).std() * 1.6)
canaux = [0.5 + pente_x * pince * echelle, 0.5 + pente_y * pince * echelle, 0.5 + hauteur / 7.0]
Image.fromarray((np.clip(np.dstack(canaux), 0, 1) * 255 + 0.5).astype("uint8")).save(sys.argv[1], optimize=True)
print(sys.argv[1], "écart des pentes :", [round(float(c.std()), 3) for c in canaux])
