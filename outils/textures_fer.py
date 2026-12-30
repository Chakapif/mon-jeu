#!/usr/bin/env python3
"""Dessine les textures du thème « Fer et parchemin » (assets/interface/themes/fer/).

    nice -n 19 python3 outils/textures_fer.py

Fer sombre, cuir usé et parchemin sont calculés ici : aucune image reprise ailleurs.
Le milieu et les côtés d'une boîte se répètent (StyleBoxTexture) : la matière est donc
périodique sur ce milieu, pour qu'on ne voie aucune couture. MARGES : la bordure à
découper, la même que dans outils/generer_themes.gd.
"""
import os

import numpy as np
from PIL import Image

ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(ICI, "..", "assets", "interface", "themes", "fer")
MARGES = {"fenetre": 36, "parchemin": 40, "cadre": 14, "bouton": 8, "case": 6, "barre": 4}

FER = (74, 74, 76)
OR = (150, 118, 62)
VERT = (86, 118, 70)
hasard = np.random.default_rng(4)


class Matiere:
    """Une image de « milieu + 2 marges » pixels, dont le milieu se répète."""

    def __init__(self, largeur, hauteur, marge):
        self.l, self.h, self.marge = largeur, hauteur, marge
        self.lt, self.ht = largeur + 2 * marge, hauteur + 2 * marge
        self.y, self.x = np.mgrid[0:self.ht, 0:self.lt]
        self.dx = np.minimum(self.x, self.lt - 1 - self.x).astype(float)
        self.dy = np.minimum(self.y, self.ht - 1 - self.y).astype(float)
        self.bord = np.minimum(self.dx, self.dy)

    def bruit(self, *couches):
        """Somme de bruits lisses : (taille du grain, force). La taille divise le milieu."""
        somme = np.zeros((self.h, self.l))
        for grain, force in couches:
            n, m = max(self.h // grain, 1), max(self.l // grain, 1)
            grille = np.tile(hasard.random((n, m)), (3, 3))
            image = Image.fromarray((grille * 255).astype("uint8")).resize((self.l * 3, self.h * 3), Image.BICUBIC)
            somme += force * (np.asarray(image, float)[self.h:2 * self.h, self.l:2 * self.l] / 255 - 0.5)
        return somme[(self.y - self.marge) % self.h, (self.x - self.marge) % self.l]


def teinte(base, lumiere):
    return np.array(base)[None, None, :] / 255 * lumiere[..., None]


def cuir(m, base, grain=1.0):
    fin = m.bruit((2, 0.30), (4, 0.22))
    relief = np.roll(fin, 1, 0) - np.roll(fin, -1, 0)
    return teinte(base, 1.0 + grain * (relief * 0.9 + m.bruit((20, 0.22), (40, 0.28))))


def fer(m, base):
    c = teinte(base, 1.0 + m.bruit((1, 0.16), (4, 0.18), (20, 0.32)))
    rouille = np.clip(m.bruit((5, 0.6), (20, 0.9)) - 0.24, 0, 1)[..., None]
    return c * (1 - rouille) + np.array((92, 58, 38)) / 255 * rouille


def cadre(m, dedans, epais, base=FER, coin=0, rivets=False):
    """Un cadre de fer autour de [dedans] : biseau, ombre portée, plaques de coin."""
    d = m.bord
    # L'ombre finit avant le milieu, qui se répète.
    ombre = max(min(m.marge - epais, 12), 1)
    image = dedans * np.clip(0.45 + 0.55 * (d - epais) / ombre, 0.45, 1)[..., None]
    haut = np.minimum(m.x, m.y) <= np.minimum(m.lt - 1 - m.x, m.ht - 1 - m.y)
    biseau = np.where(d < 2, np.where(haut, 1.45, 0.45),
                      np.where(d > epais - 2.5, np.where(haut, 0.40, 1.25), 1.0))
    metal = fer(m, base) * biseau[..., None]
    ou = d < epais
    if coin:
        diagonale = m.dx + m.dy
        ou = ou | (diagonale < coin)
        metal = np.where((np.abs(diagonale - coin) < 1.5)[..., None], metal * 0.35, metal)
    image[ou] = metal[ou]
    if rivets:
        place = epais * 0.75 + 2
        for ry in (place, m.ht - 1 - place):
            for rx in (place, m.lt - 1 - place):
                r = np.hypot(m.x - rx, m.y - ry)
                eclat = np.clip(1.25 - ((m.x - rx) + (m.y - ry)) / 7, 0.4, 1.9)[..., None]
                image = np.where((r < 3.2)[..., None], np.array((112, 108, 100)) / 255 * eclat, image)
                image = np.where(((r >= 3.2) & (r < 4.4))[..., None], image * 0.35, image)
    return np.where((d < 1)[..., None], np.array((12, 11, 10)) / 255, image)


def ecrire(nom, image, alpha=None):
    alpha = np.ones(image.shape[:2]) if alpha is None else alpha
    pixels = (np.dstack([np.clip(image, 0, 1), alpha]) * 255).astype("uint8")
    Image.fromarray(pixels, "RGBA").save(os.path.join(SORTIE, nom + ".png"), optimize=True)


def plein(m, base):
    return np.ones((m.ht, m.lt, 3)) * np.array(base) / 255


def parchemin():
    m = Matiere(360, 360, MARGES["parchemin"])
    c = teinte((205, 184, 143), 1.0 + m.bruit((1, 0.05), (3, 0.07), (20, 0.10), (60, 0.14)))
    tache = np.clip(m.bruit((12, 0.5), (40, 0.9)) - 0.25, 0, 1)[..., None] * 0.55
    c = c * (1 - tache) + np.array((120, 86, 48)) / 255 * tache
    dechire = m.bord + m.bruit((3, 5.0), (9, 7.0))
    brule = np.clip(1 - dechire / 20, 0, 1)[..., None] * 0.75
    c = c * (1 - brule) + np.array((52, 32, 18)) / 255 * brule
    ecrire("parchemin", c, np.clip((dechire - 1.5) / 1.5, 0, 1))


def main():
    os.makedirs(SORTIE, exist_ok=True)
    m = Matiere(360, 360, MARGES["fenetre"])
    ecrire("fenetre", cadre(m, cuir(m, (44, 35, 28)), 11, coin=26, rivets=True))
    m = Matiere(120, 120, MARGES["cadre"])
    ecrire("cadre", cadre(m, cuir(m, (30, 25, 21), 0.7), 5, coin=12))
    parchemin()
    # Un bouton par état ; puis ceux d'une ligne ou d'un talent marqué, au fer doré ou vert.
    m = Matiere(80, 80, MARGES["bouton"])
    peau = cuir(m, (38, 31, 26))
    for nom, lumiere, base in [("normal", 1.0, (78, 77, 78)), ("hover", 1.45, (138, 128, 108)),
                               ("pressed", 0.6, (64, 62, 62)), ("disabled", 0.75, (52, 52, 53)),
                               ("or", 1.15, OR), ("or_hover", 1.6, (190, 152, 84)),
                               ("vert", 1.0, VERT), ("vert_hover", 1.45, (112, 152, 92))]:
        ecrire("bouton_" + nom, cadre(m, peau * lumiere, 4, base))
    m = Matiere(40, 40, MARGES["case"])
    ecrire("case", cadre(m, cuir(m, (22, 19, 17), 0.6), 2, (58, 57, 58)))
    m = Matiere(80, 20, MARGES["barre"])
    ecrire("barre_fond", cadre(m, plein(m, (16, 14, 13)), 3))
    for nom, base in [("vie", (122, 27, 22)), ("mana", (38, 70, 108)), ("experience", (128, 101, 56)),
                      ("reputation", (62, 98, 84)), ("vitesse", (118, 124, 130))]:
        lumiere = 1.25 - 0.75 * m.y / (m.ht - 1) + m.bruit((2, 0.12), (10, 0.22))
        lumiere[:3] *= 1.25
        ecrire("barre_" + nom, teinte(base, lumiere) * np.where(m.bord < 1, 0.4, 1.0)[..., None])


main()
