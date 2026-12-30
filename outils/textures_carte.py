#!/usr/bin/env python3
"""Dessine à l'encre les petites images de la carte en parchemin (assets/carte/parchemin/).

    nice -n 19 python3 outils/textures_carte.py

encre.png : une planche de cases carrées ; CASES dit ce qu'il y a dans chacune, et
scripts/bdd/data/carte_parchemin.json reprend les mêmes rangs. papier.png : le
parchemin, qui se répète sans couture. Aucune image reprise ailleurs. La carte
elle-même se dessine dans le jeu, d'après le monde (scripts/carte_parchemin.gd).
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(ICI, "..", "assets", "carte", "parchemin")
POLICE = os.path.join(ICI, "..", "assets", "polices", "cinzel", "Cinzel[wght].ttf")
CASE = 128
FIN = 4  # dessiné quatre fois plus grand, puis réduit : des traits doux
COLONNES = 8
ENCRE = (62, 38, 22)
PAPIER = (222, 204, 166)
LAVIS = (150, 116, 76)
hasard = np.random.default_rng(11)


class Dessin:
    """Une case ; les places vont de 0 à 1, le pied des choses est en bas."""

    def __init__(self, cases=1):
        self.t = CASE * FIN * cases
        self.image = Image.new("RGBA", (self.t, self.t), PAPIER + (0,))
        self.d = ImageDraw.Draw(self.image)

    def fond(self, points, couleur=PAPIER):
        self.d.polygon([(x * self.t, y * self.t) for x, y in points], fill=couleur + (255,))

    def trait(self, points, large=0.018, tremble=0.006, couleur=ENCRE):
        """À la plume : le trait tremble un peu et n'appuie pas partout pareil."""
        p = np.array(points, float)
        longueurs = np.hypot(*np.diff(p, axis=0).T)
        total = longueurs.sum()
        s = np.linspace(0, total, max(int(total * self.t / 3), 2))
        cumul = np.concatenate([[0], np.cumsum(longueurs)])
        k = max(int(total / 0.07), 2)

        def lisse(force):
            return np.interp(s, np.linspace(0, total, k), hasard.normal(0, force, k))

        x = np.interp(s, cumul, p[:, 0]) + lisse(tremble)
        y = np.interp(s, cumul, p[:, 1]) + lisse(tremble)
        r = np.clip(1 + lisse(0.22), 0.5, 1.5) * large * self.t / 2
        for a, b, c in zip(x * self.t, y * self.t, r):
            self.d.ellipse((a - c, b - c, a + c, b + c), fill=couleur + (255,))

    def reduire(self, cases=1):
        # Couleurs déjà multipliées par l'opacité : pas de liseré autour des traits.
        a = np.asarray(self.image, float) / 255
        a = np.dstack([a[..., :3] * a[..., 3:], a[..., 3]])
        cote = CASE * cases
        a = a.reshape(cote, FIN, cote, FIN, 4).mean((1, 3))
        a[..., :3] /= np.maximum(a[..., 3:], 1e-6)
        a[a[..., 3] < 1e-3, :3] = np.array(PAPIER) / 255
        return Image.fromarray((np.clip(a, 0, 1) * 255).astype("uint8"), "RGBA")


OMBRE = tuple(int(p * 0.55 + l * 0.45) for p, l in zip(PAPIER, LAVIS))


def alea(centre, force):
    return centre + hasard.uniform(-force, force)


def sapin(etages, large):
    c = Dessin()
    haut, bas = 0.06, 0.84
    c.fond([(0.5, haut), (0.5 + large, bas), (0.5 - large, bas)])
    c.fond([(0.5, haut), (0.5 + large, bas), (0.52, bas)], OMBRE)
    c.trait([(0.5, bas - 0.03), (0.5, 0.97)], 0.045)
    for i in range(etages):
        a = haut + (bas - haut) * (i + 0.15) / etages
        b = haut + (bas - haut) * (i + 1.0) / etages
        l = large * (i + 1.25) / (etages + 0.25)
        for sens in (-1, 1):
            bout = 0.5 + sens * alea(l, 0.015)
            c.trait([(0.5, a), (0.5 + sens * l * 0.45, a + (b - a) * 0.45), (bout, b)], 0.026)
            c.trait([(bout, b), (0.5 + sens * l * 0.5, b - 0.035), (0.5, b - 0.01)], 0.02)
        for k in range(2 + i):
            x = 0.5 + l * (0.15 + 0.62 * (k + 0.5) / (2 + i))
            c.trait([(x, b - 0.10), (x + 0.012, b - 0.035)], 0.018)
    return c.reduire()


def montagne(sommet, epaule):
    c = Dessin()
    gauche = [(0.02, 0.96), (0.13, alea(0.76, 0.03)), (0.24, alea(0.60, 0.04)), (sommet - 0.09, 0.30), (sommet, 0.09)]
    droite = [(sommet, 0.09), (sommet + 0.09, alea(0.29, 0.02)), (epaule, alea(0.47, 0.03)), (epaule + 0.13, 0.70), (0.98, 0.96)]
    arete = [(sommet, 0.09), (sommet + 0.03, 0.28), (sommet - 0.045, 0.45), (sommet + 0.035, 0.62), (sommet - 0.02, 0.80)]
    c.fond(gauche + droite[1:])
    c.fond(arete + [(0.98, 0.96)] + droite[-2:0:-1], OMBRE)
    # Les hachures : de l'arête vers le bas de la pente, du côté de l'ombre.
    for i in range(11):
        y = 0.12 + 0.66 * (i + 0.6) / 11
        x = np.interp(y, [p[1] for p in arete], [p[0] for p in arete])
        bord = np.interp(y, [p[1] for p in droite], [p[0] for p in droite])
        l = (bord - x) * alea(0.70, 0.12)
        c.trait([(x + 0.015, y), (x + l * 0.55, y + l * 0.42), (x + l * 0.9, y + l * 0.9)], 0.016)
    for i in range(3):
        x, y = 0.16 + 0.10 * i, 0.80 - 0.13 * i
        c.trait([(x, y), (x + 0.05, y + 0.10)], 0.014)
    c.trait(arete, 0.02)
    c.trait(gauche, 0.034)
    c.trait(droite, 0.040)
    # Le pied se perd dans le papier : une chaîne se dessine sans lignes au sol.
    a = np.array(c.reduire())
    a[..., 3] = a[..., 3] * np.clip((0.99 - np.linspace(0, 1, CASE)) / 0.30, 0, 1)[:, None]
    return Image.fromarray(a, "RGBA")


def rocher():
    c = Dessin()
    bord = [(0.10, 0.94), (0.16, 0.62), (0.36, 0.42), (0.60, 0.38), (0.82, 0.60), (0.92, 0.94)]
    c.fond(bord)
    c.fond([(0.60, 0.38), (0.82, 0.60), (0.92, 0.94), (0.56, 0.94), (0.52, 0.66)], OMBRE)
    c.trait(bord + [bord[0]], 0.045)
    c.trait([(0.36, 0.42), (0.52, 0.66), (0.56, 0.92)], 0.03)
    for i in range(4):
        c.trait([(0.63 + 0.06 * i, 0.55 + 0.04 * i), (0.66 + 0.06 * i, 0.86)], 0.022)
    return c.reduire()


def creneaux(x0, x1, y, h, dents):
    pas = (x1 - x0) / (2 * dents - 1)
    ligne = []
    for i in range(2 * dents - 1):
        a, haut = x0 + i * pas, y - h if i % 2 == 0 else y
        ligne += [(a, haut), (a + pas, haut)]
    return ligne


def tour(toit):
    c = Dessin()
    x0, x1, y = 0.27, 0.73, 0.40
    c.fond([(x0, 0.96), (x0, y), (x1, y), (x1, 0.96)])
    c.fond([(0.54, y), (x1, y), (x1, 0.96), (0.54, 0.96)], OMBRE)
    if toit:
        c.fond([(x0 - 0.09, y), (0.5, 0.04), (x1 + 0.09, y)], (146, 104, 74))
        c.trait([(x0 - 0.09, y), (0.5, 0.04), (x1 + 0.09, y), (x0 - 0.09, y)], 0.04)
        for i in range(3):
            c.trait([(0.52 + 0.05 * i, 0.17 + 0.08 * i), (0.56 + 0.07 * i, y - 0.02)], 0.02)
    else:
        haut = creneaux(x0 - 0.06, x1 + 0.06, y - 0.08, 0.13, 3)
        c.fond(haut + [(x1 + 0.06, y + 0.02), (x0 - 0.06, y + 0.02)])
        c.trait([(x0 - 0.06, y + 0.02)] + haut + [(x1 + 0.06, y + 0.02), (x0 - 0.06, y + 0.02)], 0.036)
    c.trait([(x0, y + 0.02), (x0, 0.96), (x1, 0.96), (x1, y + 0.02)], 0.04)
    c.trait([(0.42, 0.58), (0.42, 0.70)], 0.045)
    for i in range(5):
        c.trait([(0.60, 0.52 + 0.09 * i), (0.70, 0.50 + 0.09 * i)], 0.018)
    return c.reduire()


def donjon():
    c = Dessin()
    c.fond([(0.14, 0.96), (0.14, 0.40), (0.30, 0.40), (0.30, 0.24), (0.70, 0.24), (0.70, 0.40), (0.86, 0.40), (0.86, 0.96)])
    c.fond([(0.58, 0.24), (0.70, 0.24), (0.70, 0.40), (0.86, 0.40), (0.86, 0.96), (0.58, 0.96)], OMBRE)
    c.trait([(0.5, 0.20), (0.5, 0.03)], 0.022)
    c.fond([(0.5, 0.03), (0.68, 0.07), (0.5, 0.12)], (140, 44, 34))
    c.trait([(0.5, 0.03), (0.68, 0.07), (0.5, 0.12)], 0.018)
    c.trait([(0.30, 0.60)] + creneaux(0.28, 0.72, 0.25, 0.07, 4) + [(0.70, 0.60)], 0.034)
    for a, b in ((0.12, 0.32), (0.68, 0.88)):
        c.trait([(a + 0.02, 0.96)] + creneaux(a, b, 0.42, 0.07, 2) + [(b - 0.02, 0.96)], 0.034)
    c.trait([(0.12, 0.96), (0.88, 0.96)], 0.036)
    c.fond([(0.42, 0.96), (0.42, 0.76), (0.5, 0.68), (0.58, 0.76), (0.58, 0.96)], ENCRE)
    for x in (0.40, 0.50, 0.60):
        c.trait([(x, 0.36), (x, 0.46)], 0.032)
    for i in range(6):
        c.trait([(0.74, 0.52 + 0.075 * i), (0.83, 0.50 + 0.075 * i)], 0.018)
    return c.reduire()


def porte():
    c = Dessin()
    c.fond([(0.12, 0.96), (0.12, 0.46), (0.88, 0.46), (0.88, 0.96)])
    c.fond([(0.70, 0.46), (0.88, 0.46), (0.88, 0.96), (0.70, 0.96)], OMBRE)
    for a, b in ((0.06, 0.34), (0.66, 0.94)):
        haut = creneaux(a, b, 0.36, 0.10, 2)
        c.fond([(a, 0.96)] + haut + [(b, 0.96)])
        c.trait([(a + 0.02, 0.96)] + haut + [(b - 0.02, 0.96)], 0.036)
    c.trait([(0.34, 0.52), (0.66, 0.52)], 0.034)
    c.fond([(0.38, 0.96), (0.38, 0.74), (0.5, 0.62), (0.62, 0.74), (0.62, 0.96)], ENCRE)
    c.trait([(0.06, 0.96), (0.94, 0.96)], 0.03)
    return c.reduire()


def fanion():
    c = Dessin()
    c.trait([(0.34, 0.95), (0.34, 0.08)], 0.16, 0.002, PAPIER)
    c.fond([(0.30, 0.03), (0.97, 0.27), (0.30, 0.56)])
    c.trait([(0.34, 0.95), (0.34, 0.08)], 0.07, 0.002)
    c.fond([(0.34, 0.09), (0.88, 0.27), (0.34, 0.48)], (44, 74, 104))
    c.trait([(0.34, 0.09), (0.88, 0.27), (0.34, 0.48), (0.34, 0.09)], 0.045, 0.002)
    return c.reduire()


def cire(base):
    """Une goutte de cire à cacheter : bord irrégulier, relief, un éclat."""
    n = CASE * 2
    y, x = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
    angle, r = np.arctan2(y, x), np.hypot(x, y)
    phase = hasard.uniform(0, 6.28, 4)
    f = r / (0.80 + sum(g * np.sin(k * angle + p) for k, g, p in zip((2, 3, 5, 7), (0.035, 0.04, 0.025, 0.012), phase)))
    lumiere = 1.0 - 0.34 * (x + y) * np.clip(f, 0, 1) - 0.34 * np.exp(-((f - 0.66) / 0.10) ** 2)
    lumiere += 0.55 * np.exp(-(((x + 0.30) / 0.22) ** 2 + ((y + 0.32) / 0.16) ** 2))
    lumiere = np.where(f > 0.90, 0.42, lumiere)
    c = np.array(base)[None, None] / 255 * lumiere[..., None]
    # Un filet de papier autour : la goutte se détache des traits d'encre.
    c = np.where((f > 1.0)[..., None], np.array(PAPIER) / 255 * 1.08, c)
    pixels = np.dstack([np.clip(c, 0, 1), np.clip((1.20 - f) * 12, 0, 1)])
    return Image.fromarray((pixels * 255).astype("uint8"), "RGBA").resize((CASE, CASE), Image.LANCZOS)


def rose():
    c = Dessin(2)

    def place(angle, r):
        a = math.radians(angle)
        return 0.5 + r * math.sin(a), 0.5 - r * math.cos(a)

    def pointe(angle, long, large, ecart):
        for sens, couleur in ((-1, PAPIER), (1, (96, 60, 34))):
            coin = place(angle + sens * ecart, large)
            c.fond([(0.5, 0.5), place(angle, long), coin], couleur)
            c.trait([(0.5, 0.5), place(angle, long), coin, (0.5, 0.5)], 0.007, 0.0015)

    for r, large in ((0.27, 0.008), (0.245, 0.005)):
        c.trait([place(a, r) for a in range(0, 366, 6)], large, 0.002)
    for angle in range(0, 360, 15):
        c.trait([place(angle, 0.245), place(angle, 0.27)], 0.006, 0)
    for angle in (45, 135, 225, 315):
        pointe(angle, 0.23, 0.06, 22.5)
    for angle in (0, 90, 180, 270):
        pointe(angle, 0.37, 0.085, 45)
    lettres = ImageFont.truetype(POLICE, int(c.t * 0.115))
    lettres.set_variation_by_axes([800])
    for lettre, x, y in (("N", 0.5, 0.065), ("S", 0.5, 0.935), ("E", 0.935, 0.5), ("O", 0.065, 0.5)):
        c.d.text((x * c.t, y * c.t), lettre, font=lettres, fill=ENCRE + (255,), anchor="mm")
    return c.reduire(2)


def papier(cote=512):
    """Fibres, taches et usure ; tout se répète d'un bord à l'autre."""
    somme = np.zeros((cote, cote))
    for grain, force in ((1, 0.045), (2, 0.05), (16, 0.06), (64, 0.10), (128, 0.10)):
        g = np.tile(hasard.random((cote // grain, cote // grain)), (3, 3))
        im = Image.fromarray((g * 255).astype("uint8")).resize((cote * 3, cote * 3), Image.BICUBIC)
        somme += force * (np.asarray(im, float)[cote:2 * cote, cote:2 * cote] / 255 - 0.5)
    bruit = hasard.random((cote, cote)) - 0.5
    fibres = sum(np.roll(bruit, (k // 5, k), (0, 1)) for k in range(-6, 7)) / 13
    c = np.array((208, 187, 146))[None, None] / 255 * (1 + somme + fibres * 0.35)[..., None]
    return Image.fromarray((np.clip(c, 0, 1) * 255).astype("uint8"), "RGB")


CASES = [
    lambda: sapin(4, 0.30), lambda: sapin(5, 0.27), lambda: sapin(3, 0.31), lambda: sapin(4, 0.24),
    lambda: montagne(0.46, 0.68), lambda: montagne(0.40, 0.60), lambda: montagne(0.54, 0.74), lambda: montagne(0.44, 0.72),
    rocher, lambda: tour(False), lambda: tour(True), donjon, porte, fanion,
    lambda: cire((172, 28, 24)), lambda: cire((52, 104, 54)),
]


def main():
    os.makedirs(SORTIE, exist_ok=True)
    planche = Image.new("RGBA", (CASE * COLONNES, CASE * 4), PAPIER + (0,))
    for rang, dessiner in enumerate(CASES):
        planche.paste(dessiner(), (rang % COLONNES * CASE, rang // COLONNES * CASE))
    planche.paste(rose(), (0, 2 * CASE))  # quatre cases à elle seule
    planche.save(os.path.join(SORTIE, "encre.png"), optimize=True)
    papier().save(os.path.join(SORTIE, "papier.png"), optimize=True)


main()
