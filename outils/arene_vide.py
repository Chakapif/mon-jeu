#!/usr/bin/env python3
"""arene_vide.py : taille l'arène de pierre qui flotte derrière le portail du sorcier.

    python3 outils/arene_vide.py        (numpy et scipy seulement)

Écrit assets/lieux/arene_vide/arene_vide.glb et pierre_levee.glb : un rond de dalles de 25 m de rayon, le
dessous arraché à la roche, douze pierres levées au bord, et des blocs à la dérive. Le dessus
des dalles est à y = 0. Les pierres viennent d'outils/taille_de_pierre.py ; les
collisions sont posées par scripts/mondes/arene_vide.gd.
"""
import math
import os

import numpy as np

import taille_de_pierre
from taille_de_pierre import Tas, nappe, pierre, tourne_y, tourne_z

ICI = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "mondes", "arene_vide")
R = np.random.default_rng(5)
RAYON = 25.0
LEVEES = 12
LEVEES_A = 22.6   # m du centre


def rond(angle):
    """Les axes d'une pierre posée en rond : X le long du cercle, Z vers le bord."""
    return tourne_y(math.pi / 2 - angle)


def dalles(tas):
    pierre(tas, (0, -0.2, 0), (2.4, 0.42, 2.4), use=1.5, teinte=0.8, casse=0.12)
    r = 1.35
    while r < RAYON:
        large = R.uniform(1.15, 1.7)
        long_voulu = R.uniform(1.3, 2.1)
        nombre = max(int(round(math.tau * (r + large / 2) / long_voulu)), 6)
        decale = R.uniform(0, math.tau)
        for k in range(nombre):
            bord = r + large - 21.5
            if bord > 0 and R.random() < (bord / 4.5) ** 2 * 0.85:
                continue  # le bord s'effrite
            a = decale + k * math.tau / nombre
            milieu = r + large / 2
            long = math.tau * milieu / nombre
            base = rond(a) @ tourne_z(R.normal(0, 0.012))
            pierre(tas, (milieu * math.cos(a), -0.2 + R.normal(0, 0.018), milieu * math.sin(a)),
                   (long * 0.985, 0.42, large * 0.975), base, use=1.3, casse=0.06)
        r += large


def dessous(tas):
    """La roche arrachée : elle descend en pointes sous les dalles."""
    lignes, colonnes = 22, 96
    g = np.zeros((lignes, colonnes + 1, 3))
    phases = R.uniform(0, math.tau, (6, 2))
    for i in range(lignes):
        v = i / (lignes - 1)
        for j in range(colonnes + 1):
            a = -j / colonnes * math.tau
            bosse = sum(math.sin(a * (3 + 4 * k) + phases[k, 0] + v * (3 + k)) / (1.4 + k) for k in range(6)) / 2.4
            r = (RAYON - 1.2) * (1 - v) ** 0.55 * (1 + 0.1 * bosse * (0.4 + v))
            y = -0.3 - 11.0 * v ** 0.8 * (1 + 0.28 * bosse) + 0.9 * math.sin(v * 31 + a * 5 + phases[1, 1]) * v
            g[i, j] = (r * math.cos(a), y, r * math.sin(a))
    n = normales(g)
    uv = np.stack(np.meshgrid(np.linspace(0, 20, colonnes + 1), np.linspace(0, 6, lignes)), axis=2)
    teinte = 0.42 + 0.3 * np.sin(np.arange(lignes) * 1.9)[:, None] * 0.4 + R.normal(0, 0.05, g.shape[:2])
    nappe(tas, g, n, uv, teinte)


def normales(g):
    """Les normales d'un quadrillage qui fait le tour (la dernière colonne répète la première)."""
    c = g[:, :-1]
    n = np.cross(np.roll(c, -1, axis=1) - np.roll(c, 1, axis=1), np.gradient(c, axis=0))
    n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6)
    if (n * (c - c.mean((0, 1)))).sum() < 0:
        n = -n
    return np.concatenate([n, n[:, :1]], axis=1)


def roc(tas, place, base, demi, haut, lignes=16, colonnes=20, pointe=0.72, creux=0.1, teinte=0.6):
    """Un seul bloc brut : une section presque carrée, qui s'amincit, des creux et une tête cassée."""
    f = R.uniform(0, math.tau, (5, 3))
    coupe = R.uniform(-0.35, 0.35, 2)
    g = np.zeros((lignes + 1, colonnes + 1, 3))
    for i in range(lignes + 1):
        v = min(i / (lignes - 1), 1.0)
        for j in range(colonnes + 1):
            t = j / colonnes * math.tau
            c, si = math.cos(t), math.sin(t)
            carre = (abs(c) ** 5 + abs(si) ** 5) ** (-1 / 5)
            bosse = sum(math.sin(c * (2 + k) * 1.7 + f[k, 0]) * math.sin(si * (2 + k) * 1.7 + f[k, 1] + v * 9 * (k + 1) * haut / 6) for k in range(5)) / 3
            r = carre * (1 - (1 - pointe) * v ** 1.4) * (1 + creux * bosse)
            if i == lignes:
                r = 0.0
            x, z = r * c * demi[0], r * si * demi[1]
            y = v * haut + (coupe[0] * x + coupe[1] * z + 0.12 * bosse) * v ** 3
            g[i, j] = np.asarray(place) + base @ np.array([x, y, z])
    n = normales(g)
    uv = np.stack(np.meshgrid(np.linspace(0, 4, colonnes + 1), np.linspace(0, haut * 0.55, lignes + 1)), axis=2)
    haut_en_bas = 0.7 + 0.3 * np.linspace(0, 1, lignes + 1)[:, None]
    nappe(tas, g, n, uv, teinte * haut_en_bas + R.normal(0, 0.03, g.shape[:2]))


def levees(tas):
    for k in range(LEVEES):
        a = k * math.tau / LEVEES + R.normal(0, 0.04)
        haut = R.uniform(2.0, 3.2) if k % 5 == 2 else R.uniform(5.4, 7.6)
        base = rond(a) @ tourne_z(R.normal(0, 0.05))
        roc(tas, (LEVEES_A * math.cos(a), -0.3, LEVEES_A * math.sin(a)), base, (R.uniform(0.8, 1.1), R.uniform(0.45, 0.6)), haut, teinte=R.uniform(0.5, 0.7))
        if haut < 4.0:  # son morceau cassé, couché à côté
            roc(tas, ((LEVEES_A - 1.8) * math.cos(a + 0.09), 0.35, (LEVEES_A - 1.8) * math.sin(a + 0.09)),
                rond(a + 0.4) @ tourne_z(math.pi / 2 - 0.06), (0.42, 0.85), 2.6, teinte=0.55)
    for _ in range(9):
        a, r = R.uniform(0, math.tau), R.uniform(20.5, 22.0)
        pierre(tas, (r * math.cos(a), 0.12, r * math.sin(a)), R.uniform(0.3, 0.7, 3), tourne_y(R.uniform(0, 3)) @ tourne_z(R.normal(0, 0.3)),
               use=2.0, teinte=R.uniform(0.5, 0.7), casse=0.12)


def derive(tas):
    """Des blocs arrachés, loin dans le vide."""
    for _ in range(40):
        a, r, y = R.uniform(0, math.tau), R.uniform(36, 125), R.normal(-6, 16)
        t = R.uniform(0.8, 2.6) * (r / 45)
        base = tourne_y(R.uniform(0, 3)) @ tourne_z(R.uniform(0, 3))
        roc(tas, (r * math.cos(a), y, r * math.sin(a)), base, R.uniform(0.6, 1.3, 2) * t, R.uniform(1.0, 2.4) * t, 10, 14, R.uniform(0.3, 0.7), 0.22, R.uniform(0.3, 0.55))


def main():
    taille_de_pierre.R, taille_de_pierre.MOUILLE = R, False
    sol, bloc, roche = Tas(), Tas(), Tas()
    dalles(sol)
    levees(bloc)
    derive(bloc)
    dessous(roche)
    os.makedirs(ICI, exist_ok=True)
    taille_de_pierre.ecrire(os.path.join(ICI, "arene_vide.glb"), {"Dalles": ("pave", sol), "Pierres": ("pierre", bloc), "Roche": ("mur", roche)})
    # Une pierre levée seule, d'un mètre de rayon : la cour de Garm en a six.
    seule = Tas()
    roc(seule, (0, -0.3, 0), np.eye(3), (0.86, 0.86), 4.9, pointe=0.8, creux=0.07, teinte=0.6)
    taille_de_pierre.ecrire(os.path.join(ICI, "pierre_levee.glb"), {"Pierres": ("pierre", seule)})


if __name__ == "__main__":
    main()
