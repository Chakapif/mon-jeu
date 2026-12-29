#!/usr/bin/env python3
"""Enlève les étoiles de l'image de la Voie lactée et garde ses lueurs.

    python3 outils/adoucir_etoiles.py assets/ciel/etoiles.webp assets/ciel/voie_lactee.webp

Une étoile n'y est qu'un point ou deux : agrandie à l'écran, elle devient un petit carré.
Le ciel (scripts/ambiance_ciel.gdshader) les dessine donc lui-même, rondes, et ne prend
ici que le fond. Demande numpy, scipy et Pillow.
"""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

source, sortie = sys.argv[1:3]
image = np.asarray(Image.open(source).convert("RGB"), np.float32) / 255.0
marge = 16  # le tour du ciel se referme : la gauche continue la droite
large = np.pad(np.pad(image, ((0, 0), (marge, marge), (0, 0)), "wrap"), ((marge, marge), (0, 0), (0, 0)), "edge")
petit = np.dstack([ndimage.median_filter(large[..., c], size=7) for c in range(3)])
# Le même filtre en plus large, sur une image quatre fois plus petite : le fond y est déjà flou.
reduit = np.dstack([ndimage.median_filter(petit[2::4, 2::4, c], size=7) for c in range(3)])
gros = ndimage.zoom(reduit, (4, 4, 1), order=1, mode="nearest", grid_mode=True)[: large.shape[0], : large.shape[1]]
# Les étoiles les plus vives font plus de sept points : une tache claire et petite s'efface aussi.
taches, nombre = ndimage.label((petit - gros).max(2) > 0.05)
aires = ndimage.sum_labels(np.ones_like(taches), taches, np.arange(nombre + 1))
etoile = ndimage.binary_dilation((taches > 0) & (aires[taches] < 160), iterations=4)
petit[etoile] = gros[etoile]
fond = ndimage.gaussian_filter(petit, (1.6, 1.6, 0))[marge:-marge, marge:-marge]
hauteur, largeur = fond.shape[0] // 2, fond.shape[1] // 2
fond = fond[: hauteur * 2, : largeur * 2].reshape(hauteur, 2, largeur, 2, 3).mean((1, 3))
# Un demi-niveau de bruit : pas d'escaliers dans les dégradés sombres.
fond += (np.random.default_rng(1).random(fond.shape) - 0.5) / 255.0
Image.fromarray((np.clip(fond, 0, 1) * 255 + 0.5).astype("uint8")).save(sortie, quality=95, method=6)
print(sortie, (largeur, hauteur), "clarté moyenne avant et après :", image.mean().round(4), fond.mean().round(4))
