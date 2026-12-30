#!/usr/bin/env python3
"""lance_orage.py : forge la lance de fer du cercle des orages.

    python3 outils/lance_orage.py        (numpy et scipy seulement)

Écrit assets/lieux/orages/lance.glb : 2,7 m, la pointe en bas à y = 0, plantée comme on la
trouve. Même outil de forme que le pont (outils/pont_pierre.py).
"""
import math
import os

import numpy as np

import taille_de_pierre as forge
from taille_de_pierre import Tas, pierre, tour, tourne_y

ICI = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "lieux", "orages")


def lame(tas):
    """Une feuille à quatre pans, l'arête au milieu."""
    niveaux = [(0.0, 0.004, 0.003), (0.1, 0.035, 0.012), (0.24, 0.058, 0.018), (0.4, 0.048, 0.02), (0.52, 0.022, 0.02)]
    p, n, i = [], [], []
    for a in range(4):
        base = len(p)
        for y, large, epais in niveaux:
            coins = [(large, 0), (0, epais), (-large, 0), (0, -epais)]
            for k in (a, (a + 1) % 4):
                p.append((coins[k][0], y, coins[k][1]))
        c0, c1 = np.array(p[base + 4]), np.array(p[base + 5])
        nn = np.array([c0[0] + c1[0], 0, (c0[2] + c1[2]) * 6.0])
        n += [nn / np.linalg.norm(nn)] * (2 * len(niveaux))
        for k in range(len(niveaux) - 1):
            q = (base + 2 * k, base + 2 * k + 1, base + 2 * k + 3, base + 2 * k + 2)
            for t in ((q[0], q[1], q[2]), (q[0], q[2], q[3])):
                m = [np.array(p[x]) for x in t]
                i.append(t if np.dot(np.cross(m[1] - m[0], m[2] - m[0]), nn) > 0 else (t[0], t[2], t[1]))
    p = np.array(p, float)
    tas.ajouter(p, n, p[:, :2] * 2.0, np.tile([0.9, 0.86, 0.8, 1.0], (len(p), 1)), i)


def main():
    fer = Tas()
    lame(fer)
    R = np.random.default_rng(4)
    hauteurs = np.linspace(0.5, 2.66, 22)
    tour(fer, [(0.027, 0.46), (0.03, 0.5)] + [(0.021 + R.normal(0, 0.0012), y) for y in hauteurs[1:-1]] + [(0.024, 2.66), (0.004, 2.7)], cotes=10, teinte=0.62)
    for y, r in ((0.52, 0.036), (0.6, 0.032), (1.5, 0.028), (1.95, 0.028), (2.6, 0.034)):  # les viroles
        tour(fer, [(r * 0.7, y - 0.02), (r, y - 0.012), (r, y + 0.012), (r * 0.7, y + 0.02)], cotes=10, teinte=0.45)
    for cote in (-1, 1):  # les deux oreilles qui arrêtent la lame
        pierre(fer, (cote * 0.075, 0.63, 0), (0.12, 0.028, 0.02), tourne_y(0), use=0.1, teinte=0.55, casse=0.008)
    os.makedirs(ICI, exist_ok=True)
    forge.ecrire(os.path.join(ICI, "lance.glb"), {"Fer": ("fer", fer)})


if __name__ == "__main__":
    main()
