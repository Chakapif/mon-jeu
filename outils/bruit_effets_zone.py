"""Fabrique assets/effets/effets_zone/bruit.png, l'image commune des effets de zone.

R : nuages. V : distance au bord d'une cellule (fissures). B : volutes fines.
A : numéro de la cellule. Se répète sans couture. python3 outils/bruit_effets_zone.py
"""
import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(7)


def nuages(case, octaves, crete=False):
    y, x = np.mgrid[0:N, 0:N] / N
    total, poids, force = np.zeros((N, N)), 0.0, 1.0
    for _ in range(octaves):
        angles = rng.uniform(0, 2 * np.pi, (case, case))
        gx, gy = np.cos(angles), np.sin(angles)
        px, py = x * case, y * case
        ix, iy = px.astype(int), py.astype(int)
        fx, fy = px - ix, py - iy
        lx, ly = (f * f * f * (f * (f * 6 - 15) + 10) for f in (fx, fy))

        def coin(dx, dy):
            i, j = (iy + dy) % case, (ix + dx) % case
            return gx[i, j] * (fx - dx) + gy[i, j] * (fy - dy)

        haut = coin(0, 0) * (1 - lx) + coin(1, 0) * lx
        bas = coin(0, 1) * (1 - lx) + coin(1, 1) * lx
        couche = haut * (1 - ly) + bas * ly
        total += force * (1 - 2 * np.abs(couche) if crete else couche)
        poids += force
        force *= 0.5
        case *= 2
    total /= poids
    return (total - total.min()) / (total.max() - total.min())


def cellules(case):
    y, x = np.mgrid[0:N, 0:N] / N * case
    decalage = rng.uniform(0.08, 0.92, (case, case, 2))
    numero = rng.uniform(0, 1, (case, case))
    ix, iy = x.astype(int), y.astype(int)
    pres, quel = np.full((N, N), 9.0), np.zeros((N, N))
    vers = np.zeros((N, N, 2))
    voisins = [(dx, dy) for dx in range(-2, 3) for dy in range(-2, 3)]

    def vecteur(dx, dy):
        i, j = (iy + dy) % case, (ix + dx) % case
        return np.dstack([ix + dx + decalage[i, j, 0] - x, iy + dy + decalage[i, j, 1] - y]), numero[i, j]

    for dx, dy in voisins:
        v, n = vecteur(dx, dy)
        d = (v ** 2).sum(2)
        mieux = d < pres
        pres = np.where(mieux, d, pres)
        quel = np.where(mieux, n, quel)
        vers[mieux] = v[mieux]
    bord = np.full((N, N), 9.0)
    for dx, dy in voisins:
        v, _ = vecteur(dx, dy)
        ecart = v - vers
        long = np.sqrt((ecart ** 2).sum(2))
        loin = long > 1e-4
        d = ((v + vers) / 2 * ecart).sum(2) / np.maximum(long, 1e-4)
        bord = np.where(loin, np.minimum(bord, d), bord)
    return np.clip(bord / 0.5, 0, 1), quel


bord, quel = cellules(9)
image = np.dstack([nuages(4, 6), bord, nuages(5, 5, True), quel])
Image.fromarray((image * 255).round().astype(np.uint8), "RGBA").save("assets/effets/effets_zone/bruit.png")
