#!/usr/bin/env python3
"""pont_pierre.py : taille le vieux pont de pierre et son brasero, pierre par pierre.

    python3 outils/pont_pierre.py        (numpy et scipy seulement)

Écrit assets/lieux/pont_pierre/pont_pierre.glb et brasero.glb. Le pont va le long de X, son
origine est au niveau du sol de ses deux bouts. Les fichiers n'ont ni image ni couleur
unie : chaque pierre a sa teinte (couleur des sommets), et le jeu y pose la vraie roche
déjà dans assets/matieres (scripts/lieux/matieres_pierre.gd). Les morceaux « -convcolonly »
deviennent des collisions à l'import (convention de Godot).

Au-dessus de la grande arche, le tablier est fait de dalles qui peuvent tomber (DALLES_X par
DALLES_Z). Tant qu'il est entier, on voit les nœuds « Milieu… », d'un seul tenant ; au premier
trou, le jeu montre à la place les « Dalle_x_z_… », une par une. « Flancs… » : la pierre
cassée, qu'on ne voit qu'au bord d'un trou. « Loin… » : le pont entier en peu de triangles.
"""
import math
import os

import numpy as np
from taille_de_pierre import R, Tas, ecrire, nappe, pierre, tour, tourne_y, tourne_z

ICI = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "lieux", "pont_pierre")

# --- Les mesures du pont, en mètres ------------------------------------------------
DEMI = 15.0           # moitié de sa longueur, d'un sol à l'autre
BOUT = 17.6           # les pavés continuent sous la terre
FLECHE = 2.3          # hauteur du tablier au milieu
LARGE = 3.8           # moitié de sa largeur, parements compris
BAS = -2.6            # les piles descendent sous le fond de la rivière
ARCHES = [(0.0, 5.2, -1.35, 2.85), (-9.2, 1.4, -0.4, 1.4), (9.2, 1.4, -0.4, 1.4)]  # x, demi-portée, naissance, hauteur
PILES = [-6.5, 6.5]
BRECHES = {1: [(-6.3, -3.4), (6.6, 8.4)], -1: [(-10.2, -8.9), (1.2, 4.3)]}  # parapets tombés
BORNES = 13.7
DALLES_X, DALLES_Z = np.linspace(-4.8, 4.8, 7), np.linspace(-2.85, 2.85, 4)  # leurs bords


def tablier(x):
    return FLECHE * (1.0 - (abs(x) / DEMI) ** 2.3)


def pente(x):
    return (tablier(x + 0.05) - tablier(x - 0.05)) / 0.1


def voute(x):
    """Hauteur du dessous de l'arche à cet endroit, ou None entre les arches."""
    for centre, demi, naissance, haut in ARCHES:
        u = (x - centre) / demi
        if abs(u) < 1.0:
            return naissance + haut * math.sqrt(1.0 - u * u)
    return None


# --- Le pont ------------------------------------------------------------------------
def decouper(de, a, petit, grand):
    """Des longueurs au hasard qui remplissent exactement de..a."""
    bords = [de]
    while bords[-1] < a - petit * 0.6:
        bords.append(bords[-1] + R.uniform(petit, grand))
    if len(bords) == 1:
        bords.append(a)
    bords[-1] = a
    return list(zip(bords, bords[1:]))


def hors_des_arches(x0, x1, y0, marge):
    """La plus longue part de x0..x1 où une pierre posée à y0 ne bouche pas une arche."""
    pas = np.linspace(x0, x1, 25)
    libre = []
    for x in pas:
        bouche = False
        for centre, demi, naissance, haut in ARCHES:
            u = (x - centre) / (demi + marge)
            if abs(u) < 1.0 and y0 < naissance + (haut + marge) * math.sqrt(1.0 - u * u):
                bouche = True
        libre.append(not bouche)
    meilleur, debut = (0, 0), None
    for k, l in enumerate(libre + [False]):
        if l and debut is None:
            debut = k
        elif not l and debut is not None:
            if k - 1 - debut > meilleur[1] - meilleur[0]:
                meilleur = (debut, k - 1)
            debut = None
    return pas[meilleur[0]], pas[meilleur[1]]


def parements(tas):
    for cote in (-1, 1):
        y = BAS
        while y < FLECHE:
            h = R.uniform(0.32, 0.48)
            for x0, x1 in decouper(-BOUT + 0.4 + R.uniform(0, 0.5), BOUT - 0.4, 0.5, 1.15):
                haut = min(y + h, tablier(x0) - 0.03, tablier(x1) - 0.03)
                if haut - y < 0.13:
                    continue
                a, b = hors_des_arches(x0, x1, y, 0.42)
                if b - a < 0.16:
                    continue
                sort = R.uniform(-0.03, 0.05)
                pierre(tas, ((a + b) / 2, (y + haut) / 2, cote * (LARGE - 0.26 + sort)), (b - a - 0.015, haut - y - 0.015, 0.52))
            y += h


def claveaux(tas):
    for centre, demi, naissance, haut in ARCHES:
        nombre = 29 if demi > 3 else 11
        angles = np.linspace(0, math.pi, nombre + 1)
        for cote in (-1, 1):
            for k in range(nombre):
                t = (angles[k] + angles[k + 1]) / 2
                bord = np.array([centre + demi * math.cos(t), naissance + haut * math.sin(t)])
                normale = np.array([math.cos(t) / demi, math.sin(t) / haut])
                normale /= np.linalg.norm(normale)
                d = (angles[k + 1] - angles[k]) * math.hypot(demi * math.sin(t), haut * math.cos(t))
                cle = demi > 3 and k == nombre // 2
                long = 0.72 if cle else R.uniform(0.48, 0.58)
                ou = bord + normale * (long / 2 - 0.02)
                base = tourne_z(math.atan2(normale[1], normale[0]) - math.pi / 2)
                pierre(tas, (ou[0], ou[1], cote * (LARGE - 0.27 + (0.12 if cle else R.uniform(0.04, 0.09)))), (d * 1.02, long, 0.58), base)


def coeur(tas_mur, tas_terre):
    """Sous les pierres : le plein du pont, le dessous des voûtes, la terre entre les pavés."""
    xs = np.linspace(-BOUT, BOUT, 141)
    for cote in (-1, 1):
        g, n, u = [], [], []
        for x in xs:
            bas = voute(x)
            bas = BAS if bas is None else bas
            g.append([(x, bas, cote * (LARGE - 0.4)), (x, max(tablier(x) - 0.06, bas), cote * (LARGE - 0.4))])
            n.append([(0, 0, cote)] * 2)
            u.append([(x * 0.3, bas * 0.3), (x * 0.3, tablier(x) * 0.3)])
        nappe(tas_mur, np.array(g, float), np.array(n, float), np.array(u, float), np.full((len(xs), 2), 0.2))
    bord = DALLES_Z[-1]
    for centre, demi, naissance, haut in ARCHES:
        grande = demi > 3
        coupe = math.acos(DALLES_X[-1] / demi) if grande else 0.0
        parts = [(0.0, coupe, 6), (coupe, math.pi - coupe, 30), (math.pi - coupe, math.pi, 6)] if grande else [(0.0, math.pi, 19)]
        for rang, (t0, t1, pas) in enumerate(parts):
            cotes = [(-LARGE + 0.1, -bord, 3), (bord, LARGE - 0.1, 3)] if grande and rang == 1 else [(-LARGE + 0.1, LARGE - 0.1, 9)]
            for z0, z1, k in cotes:
                dessous(tas_mur, (centre, demi, naissance, haut), np.linspace(t0, t1, pas), np.linspace(z0, z1, k),
                        t0 == 0.0, t1 == math.pi)
    fin = -LARGE + 0.3
    for x0, x1, pas in ((-BOUT, DALLES_X[0], 52), (DALLES_X[-1], BOUT, 52)):
        dessus(tas_terre, np.linspace(x0, x1, pas), np.linspace(fin, -fin, 13))
    for z0, z1 in ((fin, -bord), (bord, -fin)):
        dessus(tas_terre, np.linspace(DALLES_X[0], DALLES_X[-1], 39), np.linspace(z0, z1, 3))


def dessous(tas, arche, ts, zs, pied_droit=False, pied_gauche=False):
    """Le dessous d'une voûte, entre deux angles ; sous sa naissance, la pile descend tout droit."""
    centre, demi, naissance, haut = arche
    profil, long, avant = [], 0.0, None
    for t in ts:
        p = np.array([centre + demi * math.cos(t), naissance + haut * math.sin(t)])
        long += 0.0 if avant is None else np.linalg.norm(p - avant)
        avant = p
        vers = -np.array([math.cos(t) / demi, math.sin(t) / haut])
        profil.append((p[0], p[1], vers / np.linalg.norm(vers), long))
    chute = naissance - BAS
    if pied_droit:
        profil = [(profil[0][0], BAS, profil[0][2], -chute)] + profil
    if pied_gauche:
        profil = profil + [(profil[-1][0], BAS, profil[-1][2], long + chute)]
    g = np.array([[(x, y, z) for z in zs] for x, y, _, _ in profil])
    n = np.array([[(v[0], v[1], 0.0)] * len(zs) for _, _, v, _ in profil])
    u = np.array([[(z * 0.35, d * 0.35) for z in zs] for _, _, _, d in profil])
    c = np.array([[0.5 - 0.22 * (1 - abs(z) / LARGE) for z in zs]] * len(profil))
    nappe(tas, g, n, u, c)


def dessus(tas, xs, zs):
    """La terre entre les pavés."""
    g = [[(x, tablier(x) - 0.055 + 0.02 * math.sin(x * 3.1 + z * 2.3), z) for z in zs] for x in xs]
    n = [[(-pente(x), 1.0, 0)] * len(zs) for x in xs]
    u = [[(x * 0.4, z * 0.4) for z in zs] for x in xs]
    nappe(tas, np.array(g, float), np.array(n, float), np.array(u, float), np.full((len(xs), len(zs)), 0.6))


# --- Les dalles qui tombent ----------------------------------------------------------
def flanc(tas, fixe, de, a, sens, le_long_de_x):
    """La tranche cassée d'un morceau, de la voûte au pavé : un mur, et des pierres qui en sortent.
    [fixe] : sa place sur l'autre axe ; [sens] : le côté qu'on voit."""
    def ou(v, y):
        return (v, y, fixe) if le_long_de_x else (fixe, y, v)

    def haut_bas(v):
        x = v if le_long_de_x else fixe
        return voute(x), tablier(x) - 0.07
    vers = (0, 0, sens) if le_long_de_x else (sens, 0, 0)
    vs = np.linspace(de, a, max(int((a - de) / 0.4), 2) + 1)
    g = np.array([[ou(v, y) for y in haut_bas(v)] for v in vs])
    u = np.array([[(v * 0.4, y * 0.4) for y in haut_bas(v)] for v in vs])
    nappe(tas, g, np.array([[vers] * 2] * len(vs), float), u, np.full((len(vs), 2), 0.34))
    for v0, v1 in decouper(de, a, 0.5, 0.85):
        bas, haut = haut_bas((v0 + v1) / 2)
        y = bas
        while y < haut - 0.18:
            h = min(R.uniform(0.3, 0.46), haut - y)
            sort = R.uniform(-0.07, 0.04)
            m = np.array(ou((v0 + v1) / 2, y + h / 2), float) - np.array(vers) * (0.12 - sort)
            taille = (v1 - v0 - 0.03, h - 0.03, 0.26) if le_long_de_x else (0.26, h - 0.03, v1 - v0 - 0.03)
            pierre(tas, m, taille, use=1.6, teinte=R.uniform(0.42, 0.7), casse=0.07)
            y += h


def dalles(sols):
    """Une par case : ses pavés (déjà taillés, [sols]), sa terre, son dessous, ses quatre tranches."""
    morceaux, milieu, chocs = {}, {"pave": Tas(), "terre": Tas(), "mur": Tas()}, {}
    arche = ARCHES[0]
    for i, (x0, x1) in enumerate(zip(DALLES_X, DALLES_X[1:])):
        for j, (z0, z1) in enumerate(zip(DALLES_Z, DALLES_Z[1:])):
            nom = "Dalle_%d_%d" % (i, j)
            terre, mur, flancs = Tas(), Tas(), Tas()
            dessus(terre, np.linspace(x0, x1, 7), np.linspace(z0, z1, 6))
            t0, t1 = (math.acos(x / arche[1]) for x in (x1, x0))
            dessous(mur, arche, np.linspace(t0, t1, 6), np.linspace(z0, z1, 4))
            for matiere, tas in (("pave", sols[i, j]), ("terre", terre), ("mur", mur)):
                morceaux["%s_%s" % (nom, matiere)] = (matiere, tas)
                for k in range(len(tas.p)):
                    milieu[matiere].ajouter(tas.p[k], tas.n[k], tas.u[k], tas.c[k], tas.i[k] - tas.i[k].min())
            for x, sens in ((x0, -1), (x1, 1)):
                flanc(flancs, x, z0, z1, sens, False)
            for z, sens in ((z0, -1), (z1, 1)):
                flanc(flancs, z, x0, x1, sens, True)
            morceaux["Flancs_%d_%d" % (i, j)] = ("pierre", flancs)
            chocs[nom] = [(x, y, z) for x in (x0, x1) for y in (tablier(x), tablier(x) - 0.5) for z in (z0, z1)]
    autour = Tas()
    for x, sens in ((DALLES_X[0], 1), (DALLES_X[-1], -1)):
        flanc(autour, x, DALLES_Z[0], DALLES_Z[-1], sens, False)
    for z, sens in ((DALLES_Z[0], 1), (DALLES_Z[-1], -1)):
        flanc(autour, z, DALLES_X[0], DALLES_X[-1], sens, True)
    morceaux["FlancsAutour"] = ("pierre", autour)
    for matiere, tas in milieu.items():
        morceaux["Milieu_" + matiere] = (matiere, tas)
    return morceaux, chocs


def de_loin():
    """Le même pont en quelques grandes faces, sans une pierre à part."""
    taille, sol = Tas(), Tas()
    xs = np.linspace(-BOUT, BOUT, 57)
    dessus(sol, xs, np.linspace(-LARGE + 0.3, LARGE - 0.3, 3))
    for cote in (-1, 1):
        bas = [BAS if voute(x) is None else voute(x) for x in xs]
        g = np.array([[(x, b, cote * LARGE), (x, max(tablier(x), b), cote * LARGE)] for x, b in zip(xs, bas)])
        nappe(taille, g, np.array([[(0, 0, cote)] * 2] * len(xs), float), g[:, :, :2] * 0.4, np.full((len(xs), 2), 0.72))
        limites = [-BORNES + 0.5] + [v for breche in BRECHES[cote] for v in breche] + [BORNES - 0.5]
        for a, b in zip(limites[::2], limites[1::2]):
            coupes = np.linspace(a, b, max(int((b - a) / 2.0), 1) + 1)
            for c, d in zip(coupes, coupes[1:]):
                x = (c + d) / 2
                pierre(taille, (x, tablier(x) + 0.45, cote * (LARGE - 0.3)), (d - c, 1.0, 0.5), tourne_z(math.atan(pente(x))), use=0.3)
        for sx in (-1, 1):
            pierre(taille, (sx * BORNES, tablier(BORNES) + 0.5, cote * (LARGE - 0.2)), (1.05, 2.2, 1.05), use=0.3)
        for x in PILES:
            pierre(taille, (x, -0.8, cote * LARGE), (1.7, 3.4, 1.7), tourne_y(math.pi / 4), use=0.3)
    for arche in ARCHES:
        dessous(taille, arche, np.linspace(0, math.pi, 13), np.linspace(-LARGE, LARGE, 2), True, True)
    return {"Loin_pierre": ("pierre", taille), "Loin_pave": ("pave", sol)}


def paves(tas):
    """Ceux du bord vont dans [tas] ; ceux d'une dalle qui peut tomber, dans la sienne, rendue."""
    sols = {(i, j): Tas() for i in range(len(DALLES_X) - 1) for j in range(len(DALLES_Z) - 1)}
    for x0, x1 in decouper(-BOUT, BOUT, 0.46, 0.78):
        x = (x0 + x1) / 2
        base = tourne_z(math.atan(pente(x)))
        use = min(max(abs(x) - 12.0, 0.0) / 5.0, 1.0)  # usé, puis perdu dans la terre, à ses bouts
        for z0, z1 in decouper(-LARGE + 0.42 + R.uniform(-0.05, 0.05), LARGE - 0.42, 0.45, 1.05):
            if R.random() < 0.025 + 0.5 * use:
                continue
            z = (z0 + z1) / 2
            orniere = 0.035 * math.exp(-((abs(z) - 1.1) / 0.35) ** 2)  # le passage des charrettes
            penche = base @ np.array([[1, R.normal(0, 0.012), 0], [0, 1, R.normal(0, 0.012)], [0, 0, 1.0]])
            case = (int(np.searchsorted(DALLES_X, x)) - 1, int(np.searchsorted(DALLES_Z, z)) - 1)
            pierre(sols.get(case, tas), (x, tablier(x) - 0.11 - orniere + R.uniform(-0.012, 0.018), z), (x1 - x0 - 0.035, 0.24, z1 - z0 - 0.035),
                   penche, teinte=R.uniform(0.55, 0.85), casse=0.035)
    return sols


def dans_une_breche(cote, x, marge=0.0):
    return any(a - marge < x < b + marge for a, b in BRECHES[cote])


def parapets(tas):
    for cote in (-1, 1):
        for rang, (bas, haut, epais) in enumerate([(-0.05, 0.4, 0.44), (0.4, 0.78, 0.42), (0.78, 0.96, 0.56)]):
            for x0, x1 in decouper(-BORNES + 0.5, BORNES - 0.5, 0.55, 1.2 if rang < 2 else 1.5):
                x = (x0 + x1) / 2
                if rang == 0 and dans_une_breche(cote, x) and R.random() < 0.6:
                    continue
                if rang > 0 and dans_une_breche(cote, x, 0.35 * rang):
                    continue
                base = tourne_z(math.atan(pente(x)))
                if rang == 2:
                    base = base @ tourne_y(R.normal(0, 0.012))
                pierre(tas, (x, tablier(x) + (bas + haut) / 2, cote * (LARGE - 0.3 + R.uniform(-0.015, 0.015))), (x1 - x0 - 0.012, haut - bas - 0.012, epais), base)


def bornes(tas):
    for sx in (-1, 1):
        for cote in (-1, 1):
            x, z, y = sx * BORNES, cote * (LARGE - 0.2), tablier(BORNES) - 0.6
            for rang in range(5):
                for d in (-0.26, 0.26):
                    if rang % 2:
                        pierre(tas, (x + d, y + 0.2, z), (0.51, 0.388, 1.0))
                    else:
                        pierre(tas, (x, y + 0.2, z + d), (1.0, 0.388, 0.51))
                y += 0.4
            pierre(tas, (x, y + 0.09, z), (1.2, 0.18, 1.2), casse=0.07)


def becs(tas):
    """Les avant-becs des piles, en triangle, qui fendent le courant."""
    for x in PILES:
        for cote in (-1, 1):
            y, rang = BAS, 0
            while y < 1.15:
                h = R.uniform(0.34, 0.44)
                monte = max(y + h - 0.55, 0.0) / 0.8  # le chapeau se retire vers le mur
                sort, demi = 1.55 * (1 - 0.75 * monte), 1.15 * (1 - 0.35 * monte)
                for sens in (-1, 1):
                    a, b = np.array([sens * demi, 0.0]), np.array([0.0, sort])
                    longueur = np.linalg.norm(b - a)
                    d = (b - a) / longueur
                    dedans = np.array([-sens * sort, -demi]) / longueur
                    for s0, s1 in decouper(0.0, longueur + (0.12 if (rang + sens) % 2 else -0.02), 0.5, 1.0):
                        m = a + d * (s0 + s1) / 2 + dedans * 0.2
                        pierre(tas, (x + m[0], y + h / 2, cote * (LARGE - 0.05 + m[1])), (s1 - s0 - 0.012, h - 0.012, 0.46),
                               tourne_y(math.atan2(-d[1] * cote, d[0])))
                y += h
                rang += 1


def eboulis(tas):
    """Ce qui est tombé des parapets, dans la rivière."""
    for cote, breches in BRECHES.items():
        for a, b in breches:
            if abs((a + b) / 2) > 7:
                continue
            for _ in range(9):
                bascule = tourne_z(R.normal(0, 0.35)) @ tourne_y(R.uniform(0, math.pi))
                pierre(tas, (R.uniform(a - 0.6, b + 0.6) * 0.7, R.uniform(-2.15, -1.45), cote * R.uniform(4.4, 6.6)),
                       (R.uniform(0.5, 1.1), R.uniform(0.35, 0.6), R.uniform(0.4, 0.6)), bascule, use=2.0, casse=0.09)


# --- Les collisions -----------------------------------------------------------------
def boite(x0, x1, y0, y1, z0, z1):
    return [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]


def collisions():
    pieces = []
    bords = np.linspace(-BOUT, BOUT, 23)
    for a, b in zip(bords, bords[1:]):
        # Autour des dalles qui tombent, il reste un rebord de chaque côté.
        cotes = [(-LARGE + 0.05, LARGE - 0.05)]
        if abs(a + b) / 2 < DALLES_X[-1]:
            cotes = [(-LARGE + 0.05, DALLES_Z[0]), (DALLES_Z[-1], LARGE - 0.05)]
        for z0, z1 in cotes:
            pieces.append([(x, y, z) for x in (a, b) for y in (tablier(x), tablier(x) - 0.5) for z in (z0, z1)])
    for cote in (-1, 1):
        limites = [-BORNES + 0.5] + [v for breche in BRECHES[cote] for v in breche] + [BORNES - 0.5]
        for a, b in zip(limites[::2], limites[1::2]):
            coupes = np.linspace(a, b, max(int((b - a) / 2.5), 1) + 1)
            for c, d in zip(coupes, coupes[1:]):
                pieces.append([(x, y, cote * z) for x in (c, d) for y in (tablier(x) - 0.1, tablier(x) + 0.96) for z in (LARGE - 0.52, LARGE - 0.06)])
        for sx in (-1, 1):
            y, z = tablier(BORNES), cote * (LARGE - 0.2)
            pieces.append(boite(sx * BORNES - 0.52, sx * BORNES + 0.52, y - 0.6, y + 1.58, z - 0.52, z + 0.52))
        for x in PILES:
            pieces.append([(x + d, y, cote * z) for y in (BAS, 0.6) for d, z in ((-1.2, LARGE - 0.1), (1.2, LARGE - 0.1), (0.0, LARGE + 1.6))])
    for sx in (-1, 1):
        pieces.append(boite(sx * 5.2, sx * 7.8, BAS, 1.2, -LARGE, LARGE))
        pieces.append(boite(sx * 10.6, sx * 13.2, BAS, 0.3, -LARGE, LARGE))
    return pieces


# --- Le brasero ---------------------------------------------------------------------
def brasero():
    fer, charbon = Tas(), Tas()
    tour(fer, [(0.05, 0.42), (0.27, 0.47), (0.38, 0.58), (0.43, 0.72), (0.45, 0.75)])
    tour(fer, [(0.05, 0.45), (0.25, 0.5), (0.36, 0.6), (0.42, 0.75)], dedans=True, teinte=0.25)
    for rayon, y in ((0.45, 0.75), (0.31, 0.2)):
        # De bas en haut par dehors, puis redescendre par dedans : un anneau.
        tour(fer, [(rayon + 0.022 * math.cos(a), y + 0.022 * math.sin(a)) for a in np.linspace(-math.pi / 2, math.pi * 1.5, 9)])
    for k in range(3):
        a = k * math.tau / 3
        cote = np.array([-math.sin(a), 0, math.cos(a)])

        def pied(v):  # forgé, il s'écarte
            r = 0.26 + 0.2 * v ** 2 + 0.06 * math.sin(v * 3)
            return np.array([math.cos(a) * r, 0.72 * (1 - v), math.sin(a) * r])
        for s in range(6):
            p0, p1 = pied(s / 6), pied((s + 1) / 6)
            d = (p1 - p0) / np.linalg.norm(p1 - p0)
            base = np.stack([cote, d, np.cross(cote, d)], axis=1)
            pierre(fer, (p0 + p1) / 2, (0.045, np.linalg.norm(p1 - p0) + 0.02, 0.03), base, use=0.15, teinte=0.5, casse=0.008)
    for _ in range(46):
        r, a = 0.31 * math.sqrt(R.random()), R.uniform(0, math.tau)
        pierre(charbon, (r * math.cos(a), 0.7 + 0.1 * (1 - r / 0.31) + R.uniform(-0.02, 0.03), r * math.sin(a)), R.uniform(0.07, 0.14, 3),
               tourne_z(R.uniform(0, 3)) @ tourne_y(R.uniform(0, 3)), use=0.5, teinte=R.uniform(0.2, 0.7), casse=0.03)
    return {"Fer": ("fer", fer), "Charbon": ("charbon", charbon)}


def main():
    taille, sol, sous, terre = Tas(), Tas(), Tas(), Tas()
    parements(taille)
    claveaux(taille)
    parapets(taille)
    bornes(taille)
    becs(taille)
    eboulis(taille)
    sols = paves(sol)
    coeur(sous, terre)
    morceaux, chocs = dalles(sols)
    os.makedirs(ICI, exist_ok=True)
    ecrire(os.path.join(ICI, "pont_pierre.glb"), {"Pierres": ("pierre", taille), "Paves": ("pave", sol), "Coeur": ("mur", sous), "Terre": ("terre", terre),
                                                    **morceaux, **de_loin()},
           {**{"Choc%d" % k: points for k, points in enumerate(collisions())}, **chocs})
    ecrire(os.path.join(ICI, "brasero.glb"), brasero())


if __name__ == "__main__":
    main()
