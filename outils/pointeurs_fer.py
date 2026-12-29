#!/usr/bin/env python3
"""Sculpte et éclaire les pointeurs de la souris de la carte d'essai (assets/interface/signes/).

    nice -n 19 python3 outils/pointeurs_fer.py [index|epee|main]

Trois objets de fer et de cuir, décrits par leur distance à chaque point (« SDF ») puis vus
de face, éclairés comme les signes de outils/signes_fer.py. Aucune image reprise ailleurs.
Le bout qui clique est toujours en haut à gauche : « pointeurs » de signes_realistes.json.
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

from signes_fer import LUMIERE, SORTIE, bruit, ciel

COTE = 128    # la plus grande taille demandée par curseurs.json
FIN = 4
FER, CUIR, LAITON, BRAISE = range(4)


def lon(v):
    return np.sqrt((v * v).sum(-1))


def baton(p, a, b, r1, r2):
    """Un bâton arrondi de a à b, de rayon r1 puis r2."""
    a, b = np.array(a, float), np.array(b, float)
    t = np.clip(((p - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
    return lon(p - a - t[..., None] * (b - a)) - (r1 + (r2 - r1) * t)


def boite(p, c, demi, r):
    q = np.abs(p - np.array(c)) - np.array(demi) + r
    return lon(np.clip(q, 0, None)) + np.minimum(q.max(-1), 0) - r


def boule(p, c, r, plat=(1, 1, 1)):
    return (lon((p - np.array(c)) / np.array(plat)) - r) * min(plat)


def lame(p, bas, haut, largeur, epais, bout, creux=0.0):
    """Une lame dressée, coupe en losange, qui finit en pointe sur la longueur « bout »."""
    y = p[..., 1]
    part = np.clip((haut - y) / bout, 0, 1) ** 0.75
    coupe = np.abs(p[..., 0]) / largeur + np.abs(p[..., 2]) / epais
    d = (coupe - part) * min(largeur, epais) * 0.75
    if creux:  # la gorge qui court au milieu
        gorge = np.hypot(p[..., 0] / 0.55, p[..., 2] - epais * 1.05) - creux
        d = np.maximum(d, np.where(y < haut - bout * 1.2, -gorge * 0.5, -1.0))
    return np.maximum(np.maximum(d, bas - y), y - haut)


def reunir(*parts):
    d = np.stack([d for d, _ in parts])
    k = d.argmin(0)
    return d.min(0), np.array([m for _, m in parts])[k]


def tourner(p, z=0.0, x=0.0, y=0.0):
    for angle, i, j in [(z, 0, 1), (x, 1, 2), (y, 2, 0)]:
        c, s = np.cos(angle), np.sin(angle)
        q = p.copy()
        q[..., i], q[..., j] = c * p[..., i] + s * p[..., j], -s * p[..., i] + c * p[..., j]
        p = q
    return p


def epee(p):
    """Une épée courte et large, la lame vers l'ennemi ; un fil de braise court au milieu.

    Large exprès : à 36 pixels, une lame fine ne se voit plus (scripts/test_curseur.gd)."""
    p = tourner(p - np.array([-0.95, 0.95, 0.0]), z=np.pi / 4, y=0.30)
    y = p[..., 1]
    large = 0.20 + 0.05 * np.clip(-y / 1.7, 0, 1)
    corps = lame(np.stack([p[..., 0] * 0.13 / large, y, p[..., 2]], -1), -1.72, 0.0, 0.13, 0.112, 0.46, 0.028)
    fil = np.maximum(boite(p, (0, -1.08, 0.085), (0.022, 0.50, 0.05), 0.008), corps - 0.02)
    garde = boite(p - np.stack([0 * y, -0.12 * np.abs(p[..., 0]) ** 1.5, 0 * y], -1), (0, -1.76, 0), (0.46, 0.065, 0.07), 0.03)
    bouts = [(boule(p, (x, -1.795, 0), 0.087), FER) for x in (-0.46, 0.46)]
    prise = np.hypot(p[..., 0], p[..., 2]) - (0.081 + 0.010 * np.abs(np.sin((y + p[..., 0] * 0.6) * 30)))
    prise = np.maximum(prise, np.abs(y + 2.05) - 0.27) * 0.7
    return reunir((corps, FER), (fil, BRAISE), (garde, FER), *bouts, (prise, CUIR), (boule(p, (0, -2.36, 0), 0.136, (1.1, 0.85, 0.8)), LAITON))


def main_tendue(p):
    """Une main de fer ouverte, vue de dos, qui se tend vers ce qu'on fouille."""
    doigts = [(-0.255, 0.20, 0.17, (0.23, 0.20, 0.17), 0.075, 0.16), (-0.085, 0.25, 0.04, (0.27, 0.23, 0.19), 0.080, 0.16),
              (0.085, 0.23, -0.07, (0.25, 0.21, 0.18), 0.076, 0.16), (0.240, 0.16, -0.21, (0.20, 0.16, 0.14), 0.066, 0.16)]
    return gantelet(tourner(p / 0.99 - np.array([0.04, -0.05, 0.0]), z=0.50, x=-0.10, y=0.12), doigts,
                    [(0.27, -0.24, 0.0), (0.47, -0.03, 0.03), (0.53, 0.17, 0.0)])


def index(p):
    """La même main, l'index seul tendu : le pointeur ordinaire."""
    doigts = [(-0.245, 0.20, 0.02, (0.31, 0.27, 0.23), 0.088, 0.03), (-0.075, 0.23, 0.0, (0.15, 0.13, 0.10), 0.088, 1.5),
              (0.090, 0.21, -0.03, (0.14, 0.12, 0.10), 0.084, 1.5), (0.235, 0.15, -0.08, (0.12, 0.10, 0.09), 0.074, 1.5)]
    return gantelet(tourner(p / 1.02 - np.array([0.10, -0.10, 0.0]), z=0.72, x=-0.05, y=0.05), doigts,
                    [(-0.24, -0.20, 0.06), (-0.33, 0.00, 0.10), (-0.24, 0.17, 0.12)])


def gantelet(p, doigts, pouce):
    """[doigts] : place, écart, longueur des trois os, grosseur, et de combien chacun se plie."""
    parts = []
    for x, y, ecarte, os_, r, se_plie in doigts:
        ici = np.array([x, y, 0.02])
        plie = 0.02 if se_plie < 1 else 0.25
        for k, l in enumerate(os_):
            sens = np.array([-np.sin(ecarte), np.cos(ecarte), -plie])
            la = ici + sens * l
            gros = r * (1 - 0.10 * k)
            # Des écailles qui se couvrent : chacune plus large à sa base, coupée net au bout.
            ecaille = baton(p, ici, la, gros * 1.10, gros * 0.86)
            parts.append((ecaille, FER))
            parts.append((boule(p, ici + np.array([0, 0, gros * 0.30]), gros * 1.02, (1.05, 0.72, 0.95)), FER))
            ici, plie = la, plie + se_plie
    a, b, c = pouce
    parts += [(baton(p, a, b, 0.095, 0.082), FER), (baton(p, b, c, 0.082, 0.060), FER),
              (boule(p, np.array(b) + np.array([0, 0, 0.02]), 0.088), FER)]
    # Le dos de la main : trois plaques bombées, puis la manchette qui s'évase.
    for y, large, z in [(0.13, 0.325, 0.045), (-0.03, 0.315, 0.030), (-0.18, 0.285, 0.015)]:
        q = p - np.array([0, y, z - 0.35 * 0])
        bombe = np.stack([q[..., 0], q[..., 1] + 0.18 * q[..., 0] ** 2, q[..., 2] + 0.55 * q[..., 0] ** 2], -1)
        parts.append((boite(bombe, (0, 0, 0), (large, 0.105, 0.085), 0.045) * 0.8, FER))
    y = p[..., 1]
    rayon = 0.215 + 0.30 * np.clip(-(y + 0.36), 0, 1) ** 1.25
    creux = np.hypot(p[..., 0], p[..., 2] * 1.35) - rayon
    parts.append((np.maximum(creux, np.abs(y + 0.60) - 0.27) * 0.7, FER))
    parts.append((np.hypot(np.hypot(p[..., 0], p[..., 2] * 1.35) - 0.335, y + 0.87) - 0.034, LAITON))
    parts.append((np.maximum(np.hypot(p[..., 0], p[..., 2] * 1.3) - 0.235, np.abs(y + 0.335) - 0.045) * 0.8, CUIR))
    for x in (-0.16, 0.0, 0.16):
        parts.append((boule(p, (x, -0.60, 0.235 - 0.35 * x * x), 0.026), LAITON))
    return reunir(*parts)


def tailler(nom, forme):
    g = COTE * FIN
    y, x = np.mgrid[0:g, 0:g]
    x, y = (x + 0.5) / g * 2 - 1, 1 - (y + 0.5) / g * 2
    p = np.stack([x, y, np.full_like(x, 0.8)], -1).reshape(-1, 3)
    actifs = np.arange(len(p))
    touche = np.zeros(len(p), bool)
    proche = np.full(len(p), 9.0)
    for _ in range(70):
        d, _m = forme(p[actifs])
        proche[actifs] = np.minimum(proche[actifs], d)
        fini = d < 0.0015
        touche[actifs[fini]] = True
        p[actifs, 2] -= np.maximum(d, 0.0015) * 0.9
        actifs = actifs[~fini & (p[actifs, 2] > -0.8)]
        if len(actifs) == 0:
            break
    ou = np.flatnonzero(touche)
    q = p[ou]
    e = 0.004
    n = np.stack([forme(q + e * np.eye(3)[i])[0] - forme(q - e * np.eye(3)[i])[0] for i in range(3)], -1)
    n /= np.maximum(lon(n), 1e-6)[:, None]
    matiere = forme(q)[1]
    creux = sum(np.clip((h - forme(q + n * h)[0]) / h, 0, 1) * f for h, f in [(0.03, 0.35), (0.09, 0.35), (0.2, 0.3)])
    # Le martelage et les rayures : un petit hasard sur la normale.
    b1, b2 = (bruit(g, (0.03, 1.0), (0.010, 0.7), graine=s).ravel()[ou] for s in (3, 4))
    raye = (nd.gaussian_filter(np.random.default_rng(8).random((g, g)), (0.8, 5)) - 0.5).ravel()[ou]
    force = np.where(matiere == CUIR, 0.16, 0.10)
    m = n + np.stack([b1 * force + raye * 0.5, b2 * force + raye * 0.5, 0 * b1], -1)
    m /= lon(m)[:, None]
    reflet = 2 * m[:, 2:3] * m - np.array([0, 0, 1.0])
    mat = np.clip(m @ LUMIERE, 0, 1)
    sale = np.clip(0.95 + bruit(g, (0.09, 0.30), (0.03, 0.22), graine=6).ravel()[ou], 0.5, 1.25)
    metal = (0.75 * ciel(reflet) + 0.42 * mat + 0.06) * sale
    couleurs = np.array([[0.80, 0.83, 0.88], [0.34, 0.22, 0.14], [0.52, 0.38, 0.21], [1.0, 0.36, 0.10]])[matiere]
    lumiere = np.where(matiere == CUIR, 0.35 + 0.9 * mat, metal)
    rgb = couleurs * lumiere[:, None] * (1 - 0.75 * np.clip(creux, 0, 1))[:, None]
    # Un fond de rouille dans les creux du fer.
    rouille = np.clip(creux * 1.2 + bruit(g, (0.05, 0.6), graine=9).ravel()[ou] * 0.5 - 0.55, 0, 0.6)[:, None]
    rgb = np.where((matiere == FER)[:, None], rgb * (1 - rouille) + np.array([0.20, 0.11, 0.06]) * rouille, rgb)
    rgb = np.where((matiere == BRAISE)[:, None], np.array([1.0, 0.42, 0.12]), rgb)
    image = np.zeros((g * g, 4))
    image[ou, :3] = np.clip(rgb, 0, 1) ** (1 / 1.08)
    image[ou, 3] = 1
    image = image.reshape(g, g, 4)
    plein = image[..., 3].copy()
    # Un trait sombre autour, puis une ombre : il se voit sur la neige comme dans la nuit.
    dehors = nd.distance_transform_edt(plein < 0.5) / FIN
    trait = np.exp(-(dehors / 1.5) ** 2) * 0.85
    ombre = nd.shift(nd.gaussian_filter(plein, 3.0 * FIN), 2 * FIN, order=0) * 0.55
    voile = np.maximum(np.maximum(trait, ombre), plein)
    image[..., :3] = image[..., :3] * plein[..., None] + np.array([0.035, 0.028, 0.022]) * (1 - plein[..., None])
    premul = np.dstack([image[..., :3] * voile[..., None], voile])
    premul = premul.reshape(COTE, FIN, COTE, FIN, 4).mean((1, 3))
    fini = np.dstack([premul[..., :3] / np.maximum(premul[..., 3:], 1e-4), premul[..., 3]])
    Image.fromarray((np.clip(fini, 0, 1) * 255).astype("uint8"), "RGBA").save(os.path.join(SORTIE, "pointeur_%s.png" % nom), optimize=True)
    haut = np.argwhere(plein > 0.5)
    bout = haut[(haut[:, 0] + haut[:, 1]).argmin()] / g
    print("fait : %s ; le bout le plus en haut à gauche est en [%.2f, %.2f]" % (nom, bout[1], bout[0]))


FORMES = {"index": index, "epee": epee, "main": main_tendue}

if __name__ == "__main__":
    for nom in sys.argv[1:] or FORMES:
        tailler(nom, FORMES[nom])
