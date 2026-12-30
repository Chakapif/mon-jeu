"""Les pics de roche sous le sanctuaire de foudre : assets/boss_final/foudre/rochers.glb.

    python3 outils/monde_foudre/rochers.py assets/boss_final/foudre/rochers.glb [vue.jpg]

Chaque plateforme est le sommet d'un pic qui plonge dans la mer de nuages. La roche est
fendue en blocs (bruit cellulaire), avec des corniches et des piliers. Il faut numpy et scipy.
Mailles : Pic0 à Pic2 (sous une plateforme ronde), Grand (sous le sanctuaire, carré),
Loin0 à Loin2 (montagnes au loin), Loin3 (un pic sans plateforme). Le haut des quatre premiers est à y = -0,6 ou -1,3.
Comme pour pierres.glb : UV.y = -9 (sans gravure), couleur du sommet = un hasard par bloc.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "monde"))
from roches import blocs, bruit, enregistrer, facettes, vue  # noqa: E402


def pic(nom, haut, bas, rayon, cotes, etages, graine, carre=0.0, bloc=(2.6, 4.2, 2.6)):
    """rayon(t) : t de 0 en haut à 1 en bas."""
    a = np.linspace(0, 2 * np.pi, cotes, endpoint=False)
    t = np.linspace(0, 1, etages) ** 1.15
    T, A = np.meshgrid(t, a, indexing="ij")
    T, A = T.ravel(), A.ravel()
    r = rayon(T)
    if carre:
        k = np.clip(1 - T * 3.2, 0, 1)
        r = r * (k / np.maximum(np.abs(np.cos(A)), np.abs(np.sin(A))) + (1 - k))
    y = haut + (bas - haut) * T
    p = np.stack([np.sin(A) * r, y, np.cos(A) * r], 1)
    libre = np.clip(T * 9, 0, 1)       # le haut touche encore les pavés
    piliers = 1 - np.abs(bruit(p * [0.42, 0.05, 0.42], graine + 1, 3))
    corniche = np.sin(y * 0.9 + 2.0 * bruit(p * [0.1, 0.2, 0.1], graine + 2, 2))
    h1, f1 = blocs(p, bloc, graine + 3)
    h2, f2 = blocs(p, [b * 0.42 for b in bloc], graine + 4)
    pousse = (2.6 * (piliers - 0.62) + 0.35 * np.sign(corniche) * np.abs(corniche) ** 0.5
              + 1.9 * (h1 - 0.5) - 0.9 * np.exp(-f1 / 0.09) + 0.55 * (h2 - 0.5) - 0.22 * np.exp(-f2 / 0.1))
    echelle = np.minimum(1.0, r / 5.0)
    dehors = np.stack([np.sin(A), np.zeros_like(A), np.cos(A)], 1)
    p = p + dehors * (pousse * libre * echelle)[:, None]
    p[:, 1] += (0.9 * bruit(p * 0.5, graine + 5, 3) + 0.7 * (h1 - 0.5)) * libre * echelle
    tri = []
    for i in range(etages - 1):
        for j in range(cotes):
            u, v = i * cotes + j, i * cotes + (j + 1) % cotes
            w, x = u + cotes, v + cotes
            # La diagonale la plus courte : les arêtes des blocs restent vives.
            if np.linalg.norm(p[u] - p[x]) < np.linalg.norm(p[v] - p[w]):
                tri += [[u, w, x], [u, x, v]]
            else:
                tri += [[u, w, v], [v, w, x]]
    tri = np.array(tri)
    teinte = np.clip(0.18 + 0.45 * h1[tri[:, 0]] + 0.2 * (h2[tri[:, 0]] - 0.5), 0, 1)
    return (nom, *facettes(p, tri), np.repeat(teinte, 3))


def crete(nom, haut, large, long, graine, cotes=40, bas=-36.0):
    """Une montagne au loin : des arêtes déchirées, plus longue que large."""
    u = np.linspace(-1, 1, cotes)
    X, Z = [v.ravel() for v in np.meshgrid(u * long, u * large)]
    h = np.random.default_rng(graine)
    q = np.stack([X, np.zeros_like(X), Z], 1)
    q += np.stack([bruit(q * 0.06, graine + 1, 2), 0 * X, bruit(q * 0.06, graine + 2, 2)], 1) * 7.0
    ligne = np.abs(q[:, 2] / large + 0.22 * np.sin(q[:, 0] / long * 3 + h.uniform(0, 6)))
    dos = np.clip(1 - ligne, 0, 1) ** 1.25 * np.clip(1 - np.abs(q[:, 0] / long) ** 2.4, 0, 1)
    dos *= np.clip((1 - np.abs(Z) / large) / 0.3, 0, 1) * np.clip((1 - np.abs(X) / long) / 0.2, 0, 1)
    dents, force = 0.0, 0.62
    for o in range(4):
        dents = dents + force * (1 - np.abs(bruit(q * 0.055 * 2.1 ** o, graine + 10 + o, 1))) ** 2
        force *= 0.45
    y = dos * (0.30 + 0.95 * dents)
    y = bas + (haut - bas) * y / y.max()
    c, _ = blocs(np.stack([X, y, Z], 1), (5, 8, 5), graine + 3)
    y += (c - 0.5) * 3.4 * np.clip((y - bas) / 12, 0, 1)
    p = np.stack([X, y, Z], 1)
    tri = []
    for i in range(cotes - 1):
        for j in range(cotes - 1):
            a, b = i * cotes + j, i * cotes + j + 1
            w, x = a + cotes, b + cotes
            if max(y[a], y[b], y[w], y[x]) < bas + 3:
                continue
            tri += [[a, w, x], [a, x, b]] if abs(y[a] - y[x]) < abs(y[b] - y[w]) else [[a, w, b], [b, w, x]]
    tri = np.array(tri)
    return (nom, *facettes(p, tri), np.repeat(np.clip(0.15 + 0.5 * c[tri[:, 0]], 0, 1), 3))


# Resserré sous le bord, puis large dans les nuages.
rond = lambda R, creux, pied: lambda t: R * (1 - creux * np.sin(np.clip(t / 0.62, 0, 1) * np.pi) ** 1.2 + pied * np.clip((t - 0.55) / 0.45, 0, 1) ** 1.6)
if __name__ == "__main__":
    mailles = [
        pic("Pic0", -0.6, -36, rond(7.9, 0.22, 0.2), 64, 44, 10),
        pic("Pic1", -0.6, -36, rond(7.9, 0.14, 0.05), 64, 44, 30),
        pic("Pic2", -0.6, -36, rond(7.9, 0.30, 0.42), 64, 44, 50),
        pic("Grand", -1.2, -38, rond(19.4, 0.12, 0.2), 120, 40, 70, carre=1.0, bloc=(4.2, 6.5, 4.2)),
        crete("Loin0", 30, 26, 44, 90),
        crete("Loin1", 14, 20, 24, 110, 30),
        crete("Loin2", 52, 34, 62, 130, 48),
        pic("Loin3", -1.0, -36, rond(11, 0.2, 0.2), 40, 22, 150, bloc=(4, 7, 4)),
    ]
    enregistrer(sys.argv[1], mailles)
    if len(sys.argv) > 2:
        vue(sys.argv[2], mailles)
