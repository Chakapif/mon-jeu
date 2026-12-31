#!/usr/bin/env python3
"""Fabrique la première version du plan du monde de l'alpha.

  python3 outils/plan_du_monde/fabriquer_monde.py [dossier de sortie]

Écrit monde.geojson (tout ce qui se dessine et se déplace) et relief.png (l'ombre des montagnes).
Unités : le mètre. Le point 0,0 est le centre du carré, x va vers l'est, y vers le NORD.
Dans Godot : x = x et z = -y.

Règle : on ne dessine que ce que le carnet du monde décide ou propose. Le reste du sol reste gris.
Le hasard est fixe : le même programme redonne le même monde. Dès que le plan est retouché à la main,
on ne relance plus ce programme : c'est monde.geojson qui fait foi.
Il faut numpy, scipy, contourpy (installé avec matplotlib) et Pillow.
"""
import functools
import heapq
import json
import math
import pathlib
import sys

import numpy as np
from contourpy import FillType, contour_generator
from PIL import Image, ImageDraw
from scipy import ndimage as ndi
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra

ICI = pathlib.Path(__file__).resolve().parent
SORTIE = ICI.parents[1] / "carnet-du-monde/02-carte/plan"
COTE = 8192.0
N = 1024                      # cases de 8 m
PAS = COTE / N
TERRE = 45.4e6                # m² : decoupage.md
VILLE_R = 2700.0              # distance des six villes au centre : decoupage.md

REGIONS = ["Arvance", "Hrafnar", "Haeryong", "Tsurugikawa", "Iarou", "Arzour", "Mornuit"]
ANGLES = [None, 0, 60, 120, 180, 240, 300]  # aiguilles d'une montre depuis le nord
VILLES = [(0.0, 0.0)] + [(VILLE_R * math.sin(math.radians(a)), VILLE_R * math.cos(math.radians(a))) for a in ANGLES[1:]]
TOUR = [(1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 1)]

axe = (np.arange(N) + 0.5) * PAS - COTE / 2
X, Y = np.meshgrid(axe, -axe)  # la ligne 0 est au nord


def case(x, y):
    return int(np.clip((COTE / 2 - y) / PAS, 0, N - 1)), int(np.clip((x + COTE / 2) / PAS, 0, N - 1))


def flou(m, sigma):
    """Un flou gaussien dont les bords se rejoignent. Passer par Fourier rend les grands flous cent fois moins chers."""
    r = int(4 * sigma + 0.5)
    noyau = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    ligne = np.zeros(N)
    np.add.at(ligne, np.arange(-r, r + 1) % N, noyau / noyau.sum())
    f = np.fft.fft(ligne).real
    return np.fft.irfft2(np.fft.rfft2(m) * f[:, None] * f[None, :N // 2 + 1], (N, N))


@functools.lru_cache(maxsize=None)
def bruit(graine, echelle, octaves=4):
    """Un bruit doux, écart-type 1, dont les plus grandes bosses font environ `echelle` mètres."""
    r, total = np.random.default_rng(graine), np.zeros((N, N))
    for o in range(octaves):
        s = echelle / PAS / 4 / 2 ** o
        b = r.standard_normal((N, N))
        b = flou(b, s) if s > 0.6 else b
        total += b / b.std() * 0.5 ** o
    return total / total.std()


# --- Les lignes ---------------------------------------------------------------

def courbe(points, pas=10.0):
    """Une ligne souple (Catmull-Rom) qui passe par tous les points."""
    p = np.array(points, float)
    if len(p) < 3:
        p = np.array([p[0], p.mean(0), p[-1]])
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    sortie = []
    for a, b, c, d in zip(q, q[1:], q[2:], q[3:]):
        t = np.linspace(0, 1, max(2, int(np.hypot(*(c - b)) / pas)), endpoint=False)[:, None]
        sortie.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    return np.vstack(sortie + [p[-1:]])


def reechantillonner(ligne, pas):
    ligne = np.asarray(ligne, float)
    s = np.r_[0, np.cumsum(np.hypot(*np.diff(ligne, axis=0).T))]
    t = np.linspace(0, s[-1], max(2, int(round(s[-1] / pas)) + 1))
    return np.stack([np.interp(t, s, ligne[:, 0]), np.interp(t, s, ligne[:, 1])], 1)


def meandres(ligne, graine, ampleur, onde=500.0):
    """Fait onduler une ligne, sans bouger ses deux bouts."""
    ligne = reechantillonner(ligne, 15)
    d, n = np.gradient(ligne, axis=0), len(ligne)
    normale = np.stack([-d[:, 1], d[:, 0]], 1) / np.maximum(np.hypot(*d.T), 1e-6)[:, None]
    b = ndi.gaussian_filter1d(np.random.default_rng(graine).standard_normal(n + 400), onde / 60)[200:200 + n]
    s = np.arange(n) * 15.0
    return ligne + normale * (b / b.std() * ampleur * np.clip(np.minimum(s, s[-1] - s) / 200, 0, 1))[:, None]


def longueur(ligne):
    return float(np.hypot(*np.diff(np.asarray(ligne), axis=0).T).sum())


def distance_a(lignes):
    """Pour chaque case : la distance à la plus proche de ces lignes."""
    vide = np.ones((N, N), bool)
    for l in lignes:
        for x, y in reechantillonner(l, PAS / 2):
            vide[case(x, y)] = False
    return ndi.distance_transform_edt(vide) * PAS


def en_couloir(ligne, largeurs):
    """Les cases à moins d'une demi-largeur de la ligne ; la largeur change d'un bout à l'autre."""
    l = reechantillonner(ligne, PAS)
    w = np.interp(np.linspace(0, 1, len(l)), np.linspace(0, 1, len(largeurs)), largeurs) / 2
    m = np.zeros((N, N), bool)
    for (x, y), r in zip(l, w):
        (i, j), k = case(x, y), int(r / PAS) + 2
        z = np.s_[max(0, i - k):i + k + 1, max(0, j - k):j + k + 1]
        m[z] |= (X[z] - x) ** 2 + (Y[z] - y) ** 2 <= r * r
    return m


def simplifier(l, tolerance):
    """Douglas-Peucker."""
    l = np.asarray(l, float)
    garde, pile = np.zeros(len(l), bool), [(0, len(l) - 1)]
    garde[[0, -1]] = True
    while pile:
        a, b = pile.pop()
        if b <= a + 1:
            continue
        v, w = l[b] - l[a], l[a + 1:b] - l[a]
        n = np.hypot(*v)
        d = np.abs(v[0] * w[:, 1] - v[1] * w[:, 0]) / n if n > 1e-6 else np.hypot(*w.T)
        k = int(d.argmax())
        if d[k] > tolerance:
            garde[a + 1 + k] = True
            pile += [(a, a + 1 + k), (a + 1 + k, b)]
    return l[garde]


def lisser(l, sigma):
    """Arrondit les marches d'escalier ; les bouts d'une ligne ouverte ne bougent pas."""
    if np.allclose(l[0], l[-1]):
        s = np.stack([ndi.gaussian_filter1d(l[:-1, k], sigma, mode="wrap") for k in (0, 1)], 1)
        return np.vstack([s, s[:1]])
    s = np.stack([ndi.gaussian_filter1d(l[:, k], sigma, mode="nearest") for k in (0, 1)], 1)
    n = np.arange(len(l))
    f = np.clip(np.minimum(n, n[::-1]) / (3 * sigma), 0, 1)[:, None]
    return s * f + l * (1 - f)


def aire(anneau):
    a = np.asarray(anneau)
    return 0.5 * float(np.sum(a[:-1, 0] * a[1:, 1] - a[1:, 0] * a[:-1, 1]))


# --- 1. La côte ---------------------------------------------------------------

ANSES = [  # une entaille de mer : (points du large vers le fond, largeurs)
    ([(330, 4096), (240, 3700), (330, 3330), (190, 2990)], [420, 260, 200, 130]),        # fjord de la ville, Hrafnar
    ([(-760, 4096), (-660, 3650), (-780, 3330), (-690, 3060)], [380, 230, 170, 90]),     # fjord de l'ouest
    ([(1230, 4000), (1100, 3560), (1190, 3250), (1080, 3010)], [360, 220, 160, 90]),     # fjord de l'est
    ([(3700, 2250), (3230, 1900), (2820, 1590)], [900, 520, 260]),                       # golfe de Haeryong
    ([(-3750, -2250), (-3240, -1880), (-2760, -1600)], [1000, 620, 300]),                # baie d'Arzour
    ([(-4096, 60), (-3700, 20), (-3250, -40)], [620, 330, 90]),                          # estuaire du fleuve
    ([(4000, -1500), (3560, -1480), (3250, -1420)], [500, 280, 120]),                    # anse de Tsurugikawa
    ([(-2950, 2950), (-2560, 2560)], [420, 160]),                                        # grève de Mornuit
]


COLS = [(330, 1240), (1400, -640), (-1130, -2010), (650, 1870), (1230, -2230)]  # là où une route passe entre deux sommets


def garder_le_plus_grand(m):
    e, n = ndi.label(m)
    return ndi.binary_fill_holes(e == 1 + np.argmax(ndi.sum(m, e, range(1, n + 1)))) if n else m


def faire_la_terre():
    angle = np.arctan2(Y, X)
    # Un disque à peine tiré vers les coins : la mer reste plus large au milieu des côtés.
    rayon = 3800 - 70 * np.cos(4 * angle) + 75 * bruit(11, 1500, 3) + 26 * bruit(12, 320, 3)
    delta = 190 * np.exp(-((X - 40) ** 2 / 420 ** 2 + (Y + 3700) ** 2 / 330 ** 2))
    base = rayon + delta - np.hypot(X, Y)
    mer = np.zeros((N, N), bool)
    for n, (points, largeurs) in enumerate(ANSES):
        mer |= en_couloir(meandres(courbe(points), 5 + n, 22, 350), largeurs)
    creux = ndi.gaussian_filter(mer.astype(float), 1.5)
    lo, hi = -400.0, 400.0
    for _ in range(24):
        m = (lo + hi) / 2
        t = garder_le_plus_grand((base + m > 0) & (creux < 0.5))
        lo, hi = (m, hi) if t.sum() * PAS ** 2 < TERRE else (lo, m)
    return t


# --- 2. Les sept régions, de même surface -------------------------------------

def partager(terre):
    """Des frontières ondulées, réglées jusqu'à ce que les sept surfaces soient égales."""
    dx = 150 * bruit(21, 1500, 3) + 38 * bruit(22, 380, 2)
    dy = 150 * bruit(23, 1500, 3) + 38 * bruit(24, 380, 2)
    d = np.stack([(X + dx - x) ** 2 + (Y + dy - y) ** 2 for x, y in VILLES])
    dt = d[:, terre]
    poids, cible = np.zeros(7), terre.sum() / 7
    for tour in range(120):
        a = np.bincount(np.argmin(dt - poids[:, None], 0), minlength=7)
        poids += (cible - a) / cible * 1.6e6 * 0.98 ** tour
        poids -= poids.mean()
    r = np.where(terre, np.argmin(d - poids[:, None, None], 0), -1)
    for k in range(7):  # un bout détaché rejoint la région d'à côté
        e, n = ndi.label(r == k)
        if n > 1:
            r[(e > 0) & (e != 1 + ndi.sum(r == k, e, range(1, n + 1)).argmax())] = -2
    if (r == -2).any():
        i = ndi.distance_transform_edt(r < 0, return_distances=False, return_indices=True)
        r = np.where(r == -2, r[tuple(i)], r)
    return r


def arcs_de(etiquettes):
    """Coupe les limites en arcs partagés : deux régions voisines ont exactement les mêmes points."""
    e = np.pad(etiquettes, 1, constant_values=-1)
    voisins, cote = {}, {}

    def lier(a, b, g, d):
        voisins.setdefault(a, []).append(b)
        voisins.setdefault(b, []).append(a)
        cote[a, b], cote[b, a] = (g, d), (d, g)
    for i, j in zip(*np.nonzero(e[:, :-1] != e[:, 1:])):       # trait vertical, vers le bas
        lier((i, j + 1), (i + 1, j + 1), e[i, j + 1], e[i, j])
    for i, j in zip(*np.nonzero(e[:-1] != e[1:])):             # trait horizontal, vers la droite
        lier((i + 1, j), (i + 1, j + 1), e[i, j], e[i + 1, j])
    noeuds = {p for p, v in voisins.items() if len(v) != 2}
    faits, arcs = set(), []
    for p in [*noeuds, *voisins]:
        for q in voisins[p]:
            if (p, q) in faits:
                continue
            chaine = [p, q]
            faits |= {(p, q), (q, p)}
            while chaine[-1] not in noeuds and chaine[-1] != p:
                s = next(v for v in voisins[chaine[-1]] if v != chaine[-2])
                faits |= {(chaine[-1], s), (s, chaine[-1])}
                chaine.append(s)
            l = np.array([((j - 1) * PAS - COTE / 2, COTE / 2 - (i - 1) * PAS) for i, j in chaine])
            arcs.append((tuple(int(v) for v in cote[p, q]), l))
    return arcs


def anneaux(arcs, k):
    """Recolle les arcs qui bordent la région k."""
    morceaux = [(l if g == k else l[::-1]) for (g, d), l in arcs if k in (g, d)]
    cle = lambda p: (round(float(p[0]), 3), round(float(p[1]), 3))
    sortie = []
    while morceaux:
        l = [morceaux.pop(0)]
        while cle(l[-1][-1]) != cle(l[0][0]):
            l.append(morceaux.pop(next(i for i, m in enumerate(morceaux) if cle(m[0]) == cle(l[-1][-1]))))
        sortie.append(np.vstack([m[(1 if n else 0):] for n, m in enumerate(l)]))
    return sorted(sortie, key=lambda a: -abs(aire(a)))


# --- 3. L'eau et les routes ---------------------------------------------------

def couler(h, base):
    """Pour chaque case, la case où son eau descend. Tout finit dans `base` : la mer, un fleuve, un lac."""
    n = h.shape[0]
    vers, niveau = np.full(n * n, -1), np.full(n * n, np.inf)
    plat, vu, tas, ordre = h.ravel(), base.ravel().copy(), [], []
    for k in np.flatnonzero(vu):
        niveau[k] = plat[k]
        heapq.heappush(tas, (plat[k], int(k)))
    while tas:
        z, k = heapq.heappop(tas)
        ordre.append(k)
        i, j = divmod(k, n)
        for di, dj in ((0, 1), (1, 0), (0, -1), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            a, b = i + di, j + dj
            m = a * n + b
            if 0 <= a < n and 0 <= b < n and not vu[m]:
                vu[m], vers[m], niveau[m] = True, k, max(plat[m], z + 1e-3)
                heapq.heappush(tas, (niveau[m], m))
    return vers, niveau, ordre


class Routes:
    """Le chemin le moins pénible d'un point à un autre."""

    def __init__(self, cout):
        self.c = cout[::2, ::2]
        n = self.n = self.c.shape[0]
        idx, a, b, p = np.arange(n * n).reshape(n, n), [], [], []
        for di, dj in ((0, 1), (1, 0), (1, 1), (1, -1)):
            g, h = np.s_[0:n - di, max(0, -dj):n - max(0, dj)], np.s_[di:n, max(0, dj):n + min(0, dj)]
            a.append(idx[g].ravel())
            b.append(idx[h].ravel())
            p.append(((self.c[g] + self.c[h]) * math.hypot(di, dj) * PAS).ravel())
        a, b, p = map(np.concatenate, (a, b, p))
        bon = np.isfinite(p)
        self.g = coo_matrix((p[bon], (a[bon], b[bon])), (n * n, n * n)).tocsr()

    def aller(self, a, b, sigma=3):
        (i0, j0), (i1, j1) = ((v // 2 for v in case(*q)) for q in (a, b))
        _, avant = dijkstra(self.g, directed=False, indices=i0 * self.n + j0, return_predecessors=True)
        k, l = i1 * self.n + j1, []
        assert avant[k] >= 0, f"aucun chemin de {a} à {b}"
        while k >= 0:
            l.append(((k % self.n + 0.5) * 2 * PAS - COTE / 2, COTE / 2 - (k // self.n + 0.5) * 2 * PAS))
            k = avant[k]
        l = l[::-1]
        l[0], l[-1] = a, b
        return simplifier(lisser(np.array(l, float), sigma), 5)


# --- 4. Les zones -------------------------------------------------------------

def polygones(masque, tolerance=9.0, mini=2e4, flou=1.6):
    """Les contours d'une matière, trous compris."""
    m = np.pad(ndi.gaussian_filter(masque.astype(float), flou), 1)
    gx = (np.arange(N + 2) - 0.5) * PAS - COTE / 2
    sortie = []
    for pts, dec in zip(*contour_generator(gx, -gx, m, fill_type=FillType.OuterOffset).filled(0.5, 9)):
        bords = [simplifier(pts[a:b], tolerance) for a, b in zip(dec, dec[1:])]
        if abs(aire(bords[0])) > mini:
            sortie.append([bords[0]] + [b for b in bords[1:] if len(b) > 3 and abs(aire(b)) > 6e3])
    return sorted(sortie, key=lambda p: -abs(aire(p[0])))


def tache(x, y, rx, ry, tourne, graine, permis=None, surface=None):
    """Une ellipse déformée ; `surface` (m²) la gonfle ou la réduit jusqu'à la taille voulue."""
    c, s = math.cos(math.radians(tourne)), math.sin(math.radians(tourne))
    d = np.hypot(((X - x) * c + (Y - y) * s) / rx, (-(X - x) * s + (Y - y) * c) / ry) + 0.15 * bruit(graine, 330, 3)
    permis = np.ones((N, N), bool) if permis is None else permis
    seuil = 1.0 if surface is None else np.partition(d[permis], int(surface / PAS ** 2))[int(surface / PAS ** 2)]
    return garder_le_plus_grand((d < seuil) & permis)


PEUPLES = {"Arvance": "1-arvance", "Hrafnar": "2-les-hrafnar", "Tudvaen": "3-les-tudvaen", "Mornuit": "4-mornuit", "Haeryong": "5-haeryong",
           "Tsurugikawa": "6-tsurugikawa", "Anthuy": "7-anthuy", "Kokhtal": "8-kokhtal", "Nokor Roeus": "9-nokor-roeus", "Arzour": "10-arzour",
           "Iarou": "11-iarou", "Varechs": "12-les-varechs", "Bergbuar": "13-les-bergbuar", "Kéris": "14-keris"}


def sources_de(p):
    """Où lire la fiche d'un objet dans le carnet : « fichier », « fichier#titre » ou « fichier#titre@ligne du tableau »."""
    reg, mat, genre = p.get("region"), p.get("matiere"), p.get("genre")
    melange, vues = f"02-carte/regions.md#Le mélange, région par région@{reg}", f"02-carte/regions.md#Des vues, des entrées et des rivages@{reg}"
    coins, voyages, eau = "04-lieux/la-mer.md#Une raison d'aller dans chaque coin", "02-carte/chemins-et-voyages.md#", "03-histoire/conflits.md#L'eau"
    precis = {"carre": "02-carte/decoupage.md#Une terre ronde dans une mer carrée", "keris": "04-lieux/la-mer.md#La ville engloutie de Kéris",
              "barrage": eau, "eau-retenue": eau, "grand-fleuve": eau, "fleuve-navigable": voyages + "Un grand fleuve navigable",
              "eau-anthuy": "05-habitants/peuples/7-anthuy.md", "phare": "02-carte/regions.md#La côte", "recif": coins,
              "marche-de-nuit": "09-systemes/butin-et-marchands.md#Le marché de nuit"}
    if p["id"] in precis:
        return [precis[p["id"]]]
    if p["couche"] == "sous-terre":
        return ["05-habitants/peuples/15-les-harrimendi.md", "04-lieux/sous-les-montagnes.md#Les salles des nains"]
    if p["couche"] == "regions":
        return [melange, f"02-carte/surfaces-et-villes.md#Combien de villages par région@{reg}", vues]
    if p.get("peuple"):
        return [f"05-habitants/peuples/{PEUPLES[p['peuple']]}.md"]
    if genre == "sommet":
        return [vues, "02-carte/reperes.md#Un sommet à gravir par région"]
    par_genre = {"village": "02-carte/surfaces-et-villes.md#Les villes et les villages@Villages", "port": voyages + "Les bateaux",
                 "hameau": "02-carte/surfaces-et-villes.md#Les villes et les villages@Hameaux et fermes", "ile-pirate": "05-habitants/les-pirates.md#" + (f"Les six groupes@{reg}" if reg in REGIONS else "Le port où l'on ne pose pas de question"),
                 "elfes": "05-habitants/peuples/16-les-aulnes.md", "trolls": "05-habitants/peuples/17-les-trolls.md"}
    par_matiere = {"montagne": "02-carte/regions.md#Des frontières faites par le terrain", "crete": "02-carte/regions.md#Des frontières faites par le terrain",
                   "ruisseau": voyages + "La rivière", "fleuve": voyages + "La rivière", "caravane": voyages + "La route des caravanes",
                   "chemin": voyages + "Le grand chemin", "mer": voyages + "Le tour du monde en bateau", "fantome": coins, "ilot": coins}
    trouve = par_genre.get(genre) or par_matiere.get(mat) or (melange if reg in REGIONS else None)
    return [trouve] if trouve else []


MONTAGNARDS = "02-carte/regions.md#Qui vit dans les montagnes@"
HABITANTS = {  # qui y vit, et la ligne du carnet
    "nains-ouest": ("les Harrimendi, des nains : leurs plus grandes salles", MONTAGNARDS + "Entre Arzour et Iarou"),
    "nains-sud": ("les Harrimendi, des nains qui tirent le métal", MONTAGNARDS + "Au sud d'Arvance"),
    "abandon": ("plus personne : une salle abandonnée", MONTAGNARDS + "Entre Mornuit et les Hrafnar"),
    "tombes": ("les géants endormis, les Bergbuar", MONTAGNARDS + "Entre les Hrafnar et Haeryong"),
    "ermites": ("des ermites", MONTAGNARDS + "Entre Iarou et Tsurugikawa"),
    "fjords": ("des bêtes, et quelques trolls", MONTAGNARDS + "Les fjords des Hrafnar"),
    "gorges": ("des bêtes, et quelques trolls", MONTAGNARDS + "L'est de Tsurugikawa"),
    "vide": ("côté nord, le clan des hauteurs, qui descend par ce col prendre le blé d'Arvance", "02-carte/regions.md#Des frontières faites par le terrain")}


CHOISI = {"etat": "decide", "etat_place": "propose"}  # la chose est choisie, pas l'endroit


class Plan:
    def __init__(self):
        self.objets = []

    def poser(self, ident, couche, geometrie, coord, nom="", **p):
        def rond(c):
            if np.ndim(c[0]) == 0:
                return [round(float(c[0]), 1), round(float(c[1]), 1)]
            return [rond(q) for q in c]
        prop = {"id": ident, "couche": couche, "nom": nom, "etat": "propose"} | p
        prop = {k: v for k, v in prop.items() if v not in ("", None)}
        prop.setdefault("sources", sources_de(prop))
        self.objets.append({"type": "Feature", "id": ident, "properties": prop,
                            "geometry": {"type": geometrie, "coordinates": rond(coord)}})


def fabriquer():
    plan = Plan()
    terre = faire_la_terre()
    reg = partager(terre)
    large = ndi.distance_transform_edt(terre) * PAS
    arcs = []
    for (g, d), l in arcs_de(reg):
        cote = -1 in (g, d)
        arcs.append(((g, d), simplifier(lisser(l, 2.0 if cote else 7.0), 5 if cote else 7)))

    def f(a, b):
        """La frontière entre deux régions, du centre du monde vers le large."""
        l = max((l for p, l in arcs if set(p) == {REGIONS.index(a), REGIONS.index(b)}), key=longueur)
        return l if np.hypot(*l[0]) < np.hypot(*l[-1]) else l[::-1]

    # Les fleuves dont le carnet parle, et une rivière qui sert de frontière.
    ouest, est = f("Arzour", "Mornuit"), f("Haeryong", "Tsurugikawa")
    navigable = np.vstack([meandres(courbe([(-150, 1420), (-430, 1050), (-330, 600), (-430, 120), (-700, -130),
                                            (-1050, -60), tuple(ouest[0])]), 31, 26), ouest[1:]])
    grand = meandres(courbe([(1390, -760), (1800, -760), (2130, -1080), (2110, -1480), (2330, -1880), (2120, -2230),
                             (1650, -2330), (1180, -2080), (640, -2040), (190, -2230), (-240, -2560), (-170, -3010),
                             (30, -3330)]), 34, 34)
    delta = [meandres(courbe([(30, -3330), p, q]), 35 + n, 14, 250)
             for n, (p, q) in enumerate([((-190, -3560), (-330, -3990)), ((60, -3640), (40, -4096)), ((290, -3560), (450, -3990))])]
    fleuves = [("fleuve-navigable", navigable, [12, 46, 66, 74, 86], "Le fleuve navigable"),
               ("grand-fleuve", grand, [10, 32, 56, 74, 88], "Le grand fleuve"),
               ("delta-ouest", delta[0], [46, 56], "Le delta"), ("delta-milieu", delta[1], [56, 74], "Le delta"),
               ("delta-est", delta[2], [42, 56], "Le delta"),
               ("riviere-frontiere", est, [10, 26, 40], "La rivière frontière")]
    lits = np.zeros((N, N), bool)
    for _, l, w, _ in fleuves:
        lits |= en_couloir(l, w)
    lacs = [("eau-retenue", tache(2290, -1860, 210, 130, 60, 41, terre), "L'eau retenue"),
            ("eau-anthuy", tache(1560, 1010, 250, 180, 25, 42, terre), "L'eau d'Anthuy")]
    eau = lits | lacs[0][1] | lacs[1][1]
    d_eau = ndi.distance_transform_edt(~eau) * PAS

    # Les montagnes : seulement là où le carnet en demande une (frontières, fjords, cèdres, laves, gorges).
    cretes = [  # nom, ligne, hauteur, demi-largeur
        ("Hrafnar et Arvance", f("Arvance", "Hrafnar"), 330, 210),
        ("Hrafnar et Haeryong", f("Hrafnar", "Haeryong"), 330, 210),
        ("Tsurugikawa et Iarou", f("Tsurugikawa", "Iarou"), 420, 240),
        ("Iarou et Arzour", f("Iarou", "Arzour"), 430, 250),
        ("Arvance et Tsurugikawa", f("Arvance", "Tsurugikawa"), 270, 150),
        ("Arvance et Iarou", f("Arvance", "Iarou"), 210, 120),
        ("entre les fjords, à l'ouest", courbe([(-1130, 2300), (-1180, 2750), (-1060, 3150), (-1130, 3600)]), 380, 190),
        ("entre les fjords, à l'est", courbe([(650, 2250), (720, 2650), (640, 3100), (700, 3600)]), 380, 170),
        ("la montagne de cèdres", courbe([(-1500, -2680), (-1850, -2950), (-2250, -3020)]), 460, 230),
        ("les gorges", courbe([(2790, -900), (2800, -1300), (2760, -1800), (2550, -2250)]), 270, 140),
    ]
    qui = {"Hrafnar et Haeryong": "tombes", "Tsurugikawa et Iarou": "ermites", "Iarou et Arzour": "nains-ouest", "la montagne de cèdres": "nains-ouest",
           "Arvance et Iarou": "nains-sud", "Arvance et Tsurugikawa": "nains-sud", "entre les fjords, à l'ouest": "abandon",
           "entre les fjords, à l'est": "fjords", "les gorges": "gorges"}
    qui = [HABITANTS[qui.get(c[0], "vide")] for c in cretes]
    dents = 1 - np.abs(bruit(51, 620, 4)) * 0.75
    masse, au_plus_pres, chaine = np.zeros((N, N)), np.full((N, N), np.inf), np.zeros((N, N), int)
    for n, (_, l, haut, w) in enumerate(cretes):
        brut = distance_a([l])
        chaine[brut < au_plus_pres] = n
        au_plus_pres = np.minimum(au_plus_pres, brut)
        d = np.clip(brut + 40 * bruit(60 + n, 420, 3), 0, None)
        masse = np.maximum(masse, haut * np.exp(-(d / w) ** 1.6) * (0.66 + 0.5 * dents))
    villes = np.min([np.hypot(X - x, Y - y) for x, y in VILLES], 0)
    masse *= (1 - np.exp(-(villes / 420) ** 4)) * (1 - 0.95 * np.exp(-(d_eau / 90) ** 2))  # vallées creusées
    for x, y in COLS:
        masse *= 1 - 0.9 * np.exp(-((X - x) ** 2 + (Y - y) ** 2) / 190 ** 2)
    bosses = 34 * (1 - np.exp(-large / 260)) + 26 + 15 * bruit(52, 900, 5)
    h = (bosses + masse) * np.clip(large / 90, 0.05, 1) * (0.35 + 0.65 * np.clip(d_eau / 260, 0, 1))
    h = np.where(terre, np.maximum(ndi.gaussian_filter(h, 0.8), 1.0), 0.0)
    montagne = ndi.binary_opening(ndi.gaussian_filter(masse, 3) > 135, iterations=2) & terre & ~eau
    libre = terre & ~eau & ~montagne & (large > 30)

    # Les ruisseaux : l'eau descend case après case, des montagnes jusqu'à un fleuve, un lac ou la mer.
    base = (~terre | eau)[::2, ::2]
    vers, niveau, ordre = couler(h[::2, ::2], base)
    n2, base, haut = base.shape[0], base.ravel(), montagne[::2, ::2].ravel()
    pluie = np.where(haut, 256.0, 0.0) * np.where((reg == 4)[::2, ::2].ravel(), 0.3, 1.0)
    for k in reversed(ordre):
        if vers[k] >= 0:
            pluie[vers[k]] += pluie[k]
    cours = (pluie > 1.3e5) & ~base
    nourri = np.zeros(n2 * n2, bool)
    nourri[vers[np.flatnonzero(cours)]] = True
    pris, ruisseaux = np.zeros(n2 * n2, bool), []
    for k in sorted(np.flatnonzero(cours & ~nourri), key=lambda k: -niveau[k]):
        l = [int(k)]
        pris[k] = True
        while not base[l[-1]]:
            l.append(int(vers[l[-1]]))
            if pris[l[-1]]:
                break
            pris[l[-1]] = True
        assert all(niveau[a] > niveau[b] for a, b in zip(l, l[1:])), "un ruisseau remonte"
        p = np.array([((k % n2 + 0.5) * 2 * PAS - COTE / 2, COTE / 2 - (k // n2 + 0.5) * 2 * PAS) for k in l])
        if longueur(p) > 350:
            ruisseaux.append(simplifier(lisser(p, 1.8), 4))
    ruisseaux.sort(key=longueur, reverse=True)
    d_ruisseau = distance_a(ruisseaux)

    # Les paysages que le carnet nomme. La « surprise » de chaque région est à sa vraie taille : 0,6 km².
    def le_long(a, b, w, graine):
        return libre & (distance_a([f(a, b)]) + 60 * bruit(graine, 420, 3) < w)
    ici = lambda k: libre & (reg == k)
    zones = [  # ident, nom, couleur, région, masque
        ("foret-ancienne", "Forêt ancienne", "foret", 0, le_long("Arvance", "Haeryong", 170, 61) | le_long("Arvance", "Arzour", 170, 62)),
        ("foret-morte", "Forêt morte", "foret-morte", 6, le_long("Arvance", "Mornuit", 150, 63) | le_long("Mornuit", "Hrafnar", 190, 64)),
        ("marais", "Marais noyé de brume", "marais", 0, tache(-760, 560, 420, 330, 20, 71, ici(0), 6e5)),
        ("sources-chaudes", "Sources chaudes dans la glace", "glace", 1, tache(-250, 2150, 520, 260, 0, 72, ici(1), 6e5)),
        ("cerisiers", "Vallée de cerisiers", "cerisiers", 2, tache(2750, 750, 520, 260, 20, 73, ici(2), 6e5)),
        ("herbes-rouges", "Plaine d'herbes rouges", "herbes-rouges", 3, tache(3150, -950, 330, 420, 0, 74, ici(3), 6e5)),
        ("canyon", "Canyon où il pleut", "canyon", 4, tache(-780, -2350, 260, 520, 10, 75, ici(4), 6e5)),
        ("foret-des-racines", "La forêt qui avance", "foret", 3, tache(2850, -2380, 330, 260, 0, 82, ici(3), 3e5)),
        ("clairiere", "Clairière restée vivante", "clairiere", 6, tache(-1950, 1950, 420, 330, 0, 76, ici(6), 6e5)),
        ("laves", "Falaises de lave", "laves", 2, tache(3050, 2150, 520, 260, 40, 77, ici(2) & (large < 420), 6e5)),
        ("rizieres", "Rizières en terrasses", "rizieres", 2, tache(2000, 1750, 380, 260, 30, 78, ici(2) & (villes > 330), 5e5)),
        ("bambous", "Bambous", "bambous", 3, tache(1800, -1250, 260, 380, 0, 79, ici(3) & (villes > 330), 5e5)),
        ("vallee-fleurie", "Bords du fleuve : roseaux et vallées fleuries", "roseaux", 4,
         ici(4) & (villes > 330) & (distance_a([grand] + delta) + 30 * bruit(80, 300, 3) < 130)),
        ("vergers", "Vergers et vignes", "vergers", 5, tache(-1950, -1050, 420, 300, 20, 81, ici(5) & (villes > 330), 5e5)),
    ]
    occupe = np.zeros((N, N), bool)
    for n in sorted(range(len(zones)), key=lambda n: zones[n][2].startswith("foret")):  # les forêts laissent la place
        z = zones[n]
        m = z[4] & ~occupe
        occupe |= m
        zones[n] = (*z[:4], ndi.binary_opening(m, iterations=3))

    # Villages et hameaux : au bord de l'eau, sur du plat, loin les uns des autres.
    proche, interdit = np.full((N, N), np.inf), np.zeros((N, N), bool)

    def prendre(x, y, ecart):
        nonlocal proche, interdit
        d = np.hypot(X - x, Y - y)
        proche, interdit = np.minimum(proche, d), interdit | (d < ecart)
    for n, v in enumerate(VILLES):
        prendre(*v, 620 if n == 0 else 470)
    pente = np.hypot(*np.gradient(h, PAS))
    plaisir = -np.minimum(np.minimum(d_eau, d_ruisseau), large) / 170 - pente * 14 - 6 * montagne - 9 * (large < 45) + 0.35 * bruit(72, 500, 2)

    def placer(region, score, ecart):
        v = np.where((reg == region) & (d_eau > 60) & ~interdit & (proche >= ecart), score, -np.inf)
        i, j = np.unravel_index(np.argmax(v), v.shape)
        assert np.isfinite(v[i, j]), f"plus de place en {REGIONS[region]}"
        prendre(X[i, j], Y[i, j], ecart * 0.8)
        return float(X[i, j]), float(Y[i, j])
    fixes = {0: [("Tudvaen", 640, 860)], 1: [("", -700, 2960), ("", 1070, 2900)], 2: [("Anthuy", 1560, 1230)],
             3: [], 4: [("", 1080, -1960), ("", 330, -1990), ("", -50, -3190)],
             5: [("Varechs", -3130, -2560)], 6: [("", -2660, 2330)]}
    villages, hameaux = [], []
    for k, nb in enumerate([6, 2, 5, 3, 3, 4, 1]):
        for peuple, x, y in fixes[k]:
            villages.append((k, peuple, placer(k, plaisir * 0.4 - np.hypot(X - x, Y - y) / 25, 200)))
        while sum(v[0] == k for v in villages) < nb:
            villages.append((k, "", placer(k, plaisir, [760, 900, 800, 900, 700, 850, 1200][k])))
    hasard = bruit(73, 700, 1)
    for k, nb in enumerate([14, 6, 10, 7, 5, 9, 2]):
        for n in range(nb):
            hameaux.append((k, placer(k, plaisir * (0.2 if k == 4 else 0.6) + 0.8 * np.roll(hasard, 131 * n + 57 * k, (0, 1)),
                                      [330, 420, 360, 400, 520, 380, 700][k])))

    # Les routes : elles évitent les pentes, et passent l'eau au plus court.
    cout = 1 + 15 * np.clip(pente, 0, 1.5) + 1.5 * montagne + 7 * lits
    cout = np.where(large > 60, cout, 14)
    cout = np.where(terre & ~lacs[0][1] & ~lacs[1][1], cout, np.inf)
    # La caravane ne passe pas par Arvance. Elle n'entre pas non plus à Mornuit : elle longe sa frontière,
    # et s'arrête au marché de nuit, là où le grand chemin de Mornuit la croise.
    bord = f("Arvance", "Mornuit")
    chemins = {nom: Routes(np.where((reg == 0) | (reg == k), cout, np.inf)).aller(VILLES[0], VILLES[k])
               for k, nom in enumerate(REGIONS) if k}
    passage = reechantillonner(chemins["Mornuit"], 8)
    marche = tuple(passage[np.argmin([np.hypot(*(bord - q).T).min() for q in passage])])
    a_la_limite = distance_a([bord, f("Arzour", "Mornuit"), f("Mornuit", "Hrafnar")]) < 130
    dehors = Routes(np.where(((reg == 0) | (reg == 6)) & ~a_la_limite, np.inf, cout))
    caravane = [(REGIONS[a], REGIONS[b], dehors.aller(VILLES[a], VILLES[b])) for a, b in TOUR[:4]]
    caravane += [("Arzour", "Marché de nuit", dehors.aller(VILLES[5], marche)), ("Marché de nuit", "Hrafnar", dehors.aller(marche, VILLES[1]))]

    # Les ports, puis les routes de mer.
    loin = ndi.distance_transform_edt(~terre) * PAS
    ports = []
    for k, (x, y) in enumerate([(190, 2960), (2860, 1610), (3230, -1400), (60, -3850), (-2790, -1610), (-2590, 2590)], 1):
        d = np.where((loin > 0) & (loin < 30), np.hypot(X - x, Y - y), np.inf)
        i, j = np.unravel_index(np.argmin(d), d.shape)
        ports.append((k, (float(X[i, j]), float(Y[i, j]))))
    bord = COTE / 2 - np.maximum(np.abs(X), np.abs(Y))

    # Les îles pirates : deux devant chaque côte, une grande dans un coin. Entre l'île et la terre, 130 m d'eau au moins.
    en_face = reg[tuple(ndi.distance_transform_edt(~terre, return_distances=False, return_indices=True))]
    ailleurs = [(-3330, -3400), (-3700, -2660), (-3500, 3500), (3400, 3400), *(q for _, q in ports)]
    r, iles = np.random.default_rng(77), [(None, (3420, -3400), 460)]
    for k in range(1, 7):
        for _ in range(2):
            d = int(r.integers(15, 26)) * 10
            autour = np.min([np.hypot(X - x, Y - y) for x, y in ailleurs + [q for _, q, _ in iles]], 0)
            score = np.minimum(loin, 420) + np.minimum(bord, 300) + 0.22 * np.minimum(autour, 1500)
            v = np.where((en_face == k) & (loin > d / 2 + 130) & (loin < 650) & (bord > d / 2 + 70) & (autour > 520), score, -np.inf)
            i, j = np.unravel_index(np.argmax(v), v.shape)
            assert np.isfinite(v[i, j]), f"pas de place pour une île devant {REGIONS[k]}"
            iles.append((k, (float(X[i, j]), float(Y[i, j])), d))
    recifs = np.min([np.hypot(X - x, Y - y) - d / 2 for _, (x, y), d in iles], 0)
    mer = Routes(np.where(terre | (recifs < 30), np.inf, 1 + 6 * np.exp(-loin / 70) + 5 * np.exp(-bord / 90) + 5 * np.exp(-np.clip(recifs, 0, None) / 60)))
    voies = [mer.aller(ports[a - 1][1], ports[b - 1][1], 4) for a, b in TOUR]
    fantome = mer.aller((-3950, 3950), (-3050, 2950), 5)

    # --- Écriture : du dessous vers le dessus ---
    plan.poser("carre", "cadre", "Polygon", [[(-4096, -4096), (4096, -4096), (4096, 4096), (-4096, 4096), (-4096, -4096)]],
               "Le carré du monde", etat="decide")
    for k, nom in enumerate(REGIONS):
        a = anneaux(arcs, k)
        assert len(a) == 1, f"{nom} est en morceaux"
        plan.poser(f"region-{nom.lower()}", "regions", "Polygon", a, nom, region=nom)
    for ident, nom, matiere, k, m in zones:
        for n, p in enumerate(polygones(m)):
            plan.poser(f"{ident}-{n + 1}", "forets" if matiere.startswith("foret") or matiere == "bambous" else "paysages",
                       "Polygon", p, nom, matiere=matiere, region=REGIONS[k])
    for n, p in enumerate(polygones(montagne, mini=6e4)):
        dedans = Image.new("1", (N, N))
        ImageDraw.Draw(dedans).polygon([((x + COTE / 2) / PAS, (COTE / 2 - y) / PAS) for x, y in p[0]], fill=1)
        k = np.bincount(chaine[np.array(dedans)]).argmax()
        if dedans.getpixel(case(930, -1500)[::-1]):  # le massif au sud d'Arvance touche aussi la chaîne des ermites
            k = next(m for m, c in enumerate(cretes) if c[0] == "Arvance et Iarou")
        plan.poser(f"montagne-{n + 1}", "relief", "Polygon", p, "Montagnes", matiere="montagne",
                   habitants=qui[k][0], sources=[qui[k][1]])
    for n, (nom, l, _, _) in enumerate(cretes):
        plan.poser(f"crete-{n + 1}", "relief", "LineString", simplifier(reechantillonner(l, 25), 9), f"Crête : {nom}", matiere="crete", habitants=qui[n][0], sources=[qui[n][1]])
    for n, l in enumerate(ruisseaux):
        plan.poser(f"ruisseau-{n + 1}", "eau", "LineString", l, "Ruisseau", matiere="ruisseau", largeurs=[3, 9])
    for ident, l, w, nom in fleuves:
        l = l[:max(n for n, q in enumerate(l) if terre[case(*q)]) + 3]  # un fleuve s'arrête à la côte
        plan.poser(ident, "eau", "LineString", simplifier(l, 5), nom, matiere="fleuve", largeurs=w)
    for ident, m, nom in lacs:
        plan.poser(ident, "eau", "Polygon", polygones(m, 6, 1e4, 1.0)[0], nom, matiere="lac")
    for n, (x, y, t) in enumerate([(3350, 3420, 150), (3620, 3150, 95), (3130, 3700, 80), (3560, 3640, 60)]):
        plan.poser(f"ilot-{n + 1}", "paysages", "Polygon", polygones(tache(x, y, t, t * 0.75, 40 * n, 90 + n), 6, 3e3, 1)[0], "Îlot de l'archipel", matiere="ilot")
    for n, (de, a, l) in enumerate(caravane):
        plan.poser(f"caravane-{n + 1}", "chemins", "LineString", l, "La route des caravanes", matiere="caravane", de=de, a=a)
    for nom, l in chemins.items():
        plan.poser(f"chemin-{nom.lower()}", "chemins", "LineString", l, "Grand chemin", matiere="chemin", de="Arvance", a=nom)
    for (a, b), l in zip(TOUR, voies):
        plan.poser(f"mer-{a}", "chemins", "LineString", l, "Route de mer", matiere="mer", de=REGIONS[a], a=REGIONS[b])
    plan.poser("route-fantome", "chemins", "LineString", fantome, "La route du navire fantôme", matiere="fantome")
    for (x, y), nom in zip(VILLES, REGIONS):
        plan.poser(f"ville-{nom.lower()}", "lieux", "Point", (x, y), nom, etat="decide", etat_place="propose", genre="ville",
                   region=nom, peuple=nom, taille=600 if nom == "Arvance" else 375)
    for n, (k, peuple, p) in enumerate(villages):
        plan.poser(f"village-{peuple.lower() or n + 1}", "lieux", "Point", p, f"Village des {peuple}" if peuple else f"Village {n + 1}", genre="village", region=REGIONS[k], taille=125, peuple=peuple)
    for n, (k, p) in enumerate(hameaux):
        plan.poser(f"hameau-{n + 1}", "lieux", "Point", p, f"Hameau {n + 1}", genre="hameau", region=REGIONS[k], taille=60)
    for k, p in ports:
        plan.poser(f"port-{REGIONS[k].lower()}", "lieux", "Point", p, f"Port de {REGIONS[k]}", genre="port", region=REGIONS[k])
    for ident, nom, p, k, plus in [
            ("keris", "Kéris", (-3330, -3400), None, {"genre": "ville-cachee", "peuple": "Kéris", "taille": 375, **CHOISI}),
            ("nokor-roeus", "Nokor Roeus", (2980, -2130), 3, {"genre": "ruine", "peuple": "Nokor Roeus"}),
            ("tombes-bergbuar", "Tombes des Bergbuar", (1000, 2250), 1, {"genre": "tombes", "peuple": "Bergbuar"}),
            ("camp-kokhtal", "Camp de Kokhtal", (820, -2420), 4, {"genre": "camp", "peuple": "Kokhtal"}),
            ("marche-de-nuit", "Marché de nuit", marche, 6, {"genre": "marche"}),
            ("barrage", "Le barrage", (2150, -2190), 3, {"genre": "ouvrage"}),
            ("phare", "Le phare", (-3500, -290), 5, {"genre": "phare"}),
            ("recif", "Récif et épaves", (-3700, -2660), None, {"genre": "recif"})]:
        plan.poser(ident, "lieux", "Point", p, nom, region=REGIONS[k] if k is not None else "La mer", **plus)
    for k, nom, p in [(0, "La colline d'Arvance", (520, -900)), (1, "Le col des Hrafnar", (420, 1290)), (2, "Le haut des colonnes de lave", (2900, 2060)),
                      (3, "La crête de Tsurugikawa", (2720, -1960)), (4, "Le rocher d'Iarou", (850, -3050)), (5, "Le sommet enneigé d'Arzour", (-1720, -2860)),
                      (6, "La tour en ruine de Mornuit", (-3050, 700))]:
        plan.poser(f"sommet-{REGIONS[k].lower()}", "lieux", "Point", p, nom, genre="sommet", region=REGIONS[k])
    for n, (k, p, d) in enumerate(iles):
        t = np.linspace(0, 2 * math.pi, 23)[:-1]
        rayon = d / 2 * (1 + sum(r.uniform(-0.16, 0.16) * np.cos(q * t + r.uniform(0, 6.3)) for q in (2, 3, 4, 5)))
        contour = [[round(float(a)), round(float(b))] for a, b in zip(rayon * np.cos(t), rayon * np.sin(t))]
        plan.poser(f"ile-pirate-{n}" if n else "grande-ile-pirate", "lieux", "Point", p, f"Île pirate {n}" if n else "Le port de tous les pirates",
                   etat="decide", etat_place="propose", genre="ile-pirate", region=REGIONS[k] if k else "La mer", taille=d, contour=contour)
    # Sous la montagne : des nains dans deux chaînes seulement. Une galerie relie leurs salles, sous les frontières.
    fond = ndi.distance_transform_edt(montagne) * PAS

    def au_coeur(x, y, rayon=520):
        """L'endroit le plus enfoui de la montagne, autour d'un point."""
        i, j = np.unravel_index(np.argmax(np.where(np.hypot(X - x, Y - y) < rayon, fond, -1)), fond.shape)
        return float(X[i, j]), float(Y[i, j])
    salles = [(au_coeur(-1700, -2750), ["Arzour"]), (au_coeur(-950, -1550), ["Arzour", "Iarou"]), (au_coeur(930, -1500), ["Arvance", "Iarou", "Tsurugikawa"])]
    pied = montagne & (fond < 14) & (large > 90)
    for n, ((x, y), vers_ou) in enumerate(salles, 1):
        plan.poser(f"salle-{n}", "sous-terre", "Point", (x, y), f"Grande salle {n}", genre="salle", taille=150, **CHOISI)
        for q, nom in enumerate(vers_ou):
            d = np.where(pied & (reg == REGIONS.index(nom)), np.hypot(X - x, Y - y), np.inf)
            i, j = np.unravel_index(np.argmin(d), d.shape)
            porte = (float(X[i, j]), float(Y[i, j]))
            plan.poser(f"porte-{n}-{q + 1}", "sous-terre", "Point", porte, f"Porte vers {nom}", genre="porte", region=nom, principale=n > 1 and q == 0, **CHOISI)
            plan.poser(f"boyau-{n}-{q + 1}", "sous-terre", "LineString", [(x, y), porte], "Galerie", matiere="galerie")
    for n in (0, 1):
        l = simplifier(meandres(courbe([salles[n][0], salles[n + 1][0]]), 200 + n, 45, 700), 8)
        plan.poser(f"galerie-{n + 1}", "sous-terre", "LineString", l, "Galerie", matiere="galerie")
    plan.poser("salle-abandonnee", "sous-terre", "Point", au_coeur(-1130, 2800), "Salle abandonnée", genre="salle-abandonnee", sources=["04-lieux/sous-les-montagnes.md#La salle abandonnée"])
    plan.poser("ermites", "sous-terre", "Point", au_coeur(1500, -2900), "Les ermites", genre="ermites", sources=[HABITANTS["ermites"][1]])

    # Les elfes dans deux forêts, les trolls au marais, sous trois ponts et dans les montagnes sauvages.
    for n, (x, y) in enumerate([(960, 420), (2830, -2380)], 1):
        plan.poser(f"elfes-{n}", "sans-region", "Point", (x, y), "Les Aulnes, des elfes", genre="elfes", etat="decide", etat_place="propose")

    def pont(route, fleuve):
        """L'endroit où une route passe au-dessus d'un fleuve."""
        q = reechantillonner(route, 6)
        d = [np.hypot(*(reechantillonner(fleuve, 10) - c).T).min() for c in q]
        return tuple(q[int(np.argmin(d))])
    repaires = [("Le troll du marais", (-900, 760)), ("Le troll du pont", pont(caravane[4][2], navigable)), ("Le troll du pont", pont(caravane[2][2], grand)),
                ("Le troll du pont", pont(caravane[1][2], est)), ("Les trolls de la montagne", au_coeur(700, 3100)), ("Les trolls de la montagne", au_coeur(2780, -1950))]
    for n, (nom, p) in enumerate(repaires, 1):
        plan.poser(f"trolls-{n}", "sans-region", "Point", p, nom, genre="trolls", etat="decide", etat_place="propose")
    return plan, {"terre": terre, "reg": reg, "h": h, "montagne": montagne}


def ombrer(h, montagne):
    """L'ombre des montagnes, transparente partout ailleurs."""
    z = ndi.gaussian_filter(h, 1.6) * 1.5
    gy, gx = np.gradient(z, PAS)
    lum = (-gx * -0.62 + gy * 0.62 + 0.62) / np.sqrt(1 + gx ** 2 + gy ** 2)
    lum = np.clip(lum, 0, 1)
    haut = np.clip((h - 270) / 170, 0, 1)[..., None]
    couleur = (np.array([165, 148, 127]) * (1 - haut) + np.array([232, 229, 224]) * haut) * (0.6 + 0.62 * lum[..., None])
    alpha = np.clip(ndi.gaussian_filter(montagne.astype(float), 1.3) * 1.6 - 0.3, 0, 1) * 255
    return Image.fromarray(np.dstack([np.clip(couleur, 0, 255), alpha]).astype(np.uint8), "RGBA")


if __name__ == "__main__":
    sortie = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else SORTIE
    sortie.mkdir(parents=True, exist_ok=True)
    plan, d = fabriquer()
    with open(sortie / "monde.geojson", "w", encoding="utf-8") as sorti:
        sorti.write('{"type": "FeatureCollection", "features": [\n')
        sorti.write(",\n".join(json.dumps(o, ensure_ascii=False) for o in plan.objets) + "\n]}\n")
    ombrer(d["h"], d["montagne"]).quantize(160, method=Image.Quantize.FASTOCTREE).save(sortie / "relief.png", optimize=True)
    print(f"{len(plan.objets)} objets. Terre : {d['terre'].sum() * PAS ** 2 / 1e6:.2f} km², "
          f"montagnes : {d['montagne'].sum() * PAS ** 2 / 1e6:.2f} km²")
    for o in plan.objets:
        if o["properties"]["couche"] == "regions":
            print(f"  {o['properties']['nom']} : {abs(aire(o['geometry']['coordinates'][0])) / 1e6:.2f} km²")
    tour = sum(longueur(o["geometry"]["coordinates"]) for o in plan.objets if o["properties"].get("matiere") == "caravane")
    print(f"  route des caravanes : {tour / 1000:.1f} km")
