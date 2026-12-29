"""Le bruit des ciels, des nuages et du sable des plateformes : assets/boss_final/monde/bruit.webp.

    python3 outils/monde/bruit.py assets/boss_final/monde/bruit.webp

512 x 512, sans couture. Rouge : de grandes masses douces. Vert : des bouffées rondes, comme
un nuage d'orage. Bleu : un grain fin. Chaque canal a pour milieu 0,5 et va de 0 à 1.
Il faut numpy, scipy et Pillow.
"""
import sys

import numpy as np
from PIL import Image
from scipy.spatial import cKDTree

N = 512
hasard = np.random.default_rng(17)


def etaler(a):
    """Milieu 0,5, écart 0,17 : les seuils des shaders comptent dessus."""
    return np.clip(0.5 + (a - a.mean()) / a.std() * 0.17, 0, 1)


def fractal(pente, depuis):
    """Un bruit de pente donnée, sans rien de plus grand que 1/depuis de l'image."""
    f = np.fft.fftfreq(N) * N
    k = np.hypot(*np.meshgrid(f, f))
    force = np.where(k >= depuis, np.maximum(k, 1) ** -pente, 0) * np.exp(-(k / 170) ** 2)
    return etaler(np.fft.ifft2(np.fft.fft2(hasard.normal(size=(N, N))) * force).real)


def bouffees(cases):
    """Des boules serrées : 1 au milieu de chacune, 0 entre elles."""
    germes = hasard.uniform(0, N, size=(cases * cases, 2))
    y, x = np.mgrid[0:N, 0:N]
    d, _ = cKDTree(germes, boxsize=N).query(np.stack([y.ravel(), x.ravel()], 1).astype(float), k=1)
    return np.clip(1 - (d.reshape(N, N) / (N / cases) / 0.85) ** 2, 0, 1)


def plier(a, dx, dy):
    """Déplace l'image d'après un autre bruit : les ronds s'enroulent."""
    y, x = np.mgrid[0:N, 0:N]
    return a[(y + (dy - 0.5) * 90).astype(int) % N, (x + (dx - 0.5) * 90).astype(int) % N]


masses = fractal(1.75, 2)
rondes = sum(plier(bouffees(c), fractal(1.9, 2), fractal(1.9, 2)) * p for c, p in ((5, 1.0), (10, 0.6), (21, 0.36), (43, 0.2)))
fin = fractal(1.15, 5)
image = np.stack([masses, etaler(rondes), fin], 2)
Image.fromarray((image * 255).round().astype("u1")).save(sys.argv[1], lossless=True)
