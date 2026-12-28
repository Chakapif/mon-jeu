#!/usr/bin/env python3
"""Fabrique assets/creatures/infernal/infernal.glb : une créature de blocs de roche
et de lave. Tout est à nous sauf trois choses déjà dans le jeu : le squelette et les
gestes KayKit (CC0) et le grain de roche.webp (Poly Haven, CC0).

    python3 outils/fabriquer_infernal.py            (numpy, scipy, Pillow)

Chaque bloc est un caillou à facettes (l'enveloppe de points tirés sur un ellipsoïde),
tenu par un seul os. Le tirage est fixe : relancer redonne le même fichier.
"""
import json, os, struct, sys
import numpy as np
from PIL import Image, ImageFilter
from scipy.spatial import ConvexHull

ICI = os.environ.get("PROJET") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
GESTES = os.path.join(ICI, "assets/kaykit/character-animations/gltf/Rig_Medium")
SORTIE = os.path.join(ICI, "assets/creatures/infernal/infernal.glb")
COTE = 1024  # côté de l'image, en pixels

# Clip du jeu -> (fichier, clip KayKit)
CLIPS = {
    "Repos": ("Special", "Skeletons_Idle"),
    "Marche": ("Special", "Skeletons_Walking"),
    "Touche": ("General", "Hit_A"),
    "Mort": ("Special", "Skeletons_Death"),
    "Surgit": ("Special", "Skeletons_Spawn_Ground"),
}
# Notre propre coup : les deux poings levés, tenus en l'air, puis écrasés au sol à
# 1,3 s. (instant, allure, dos penché en degrés, bras, avant-bras) ; directions du bras
# gauche, le droit est son reflet. Entre deux poses : "doux", ou "sec" (il accélère).
COUP = [
    (0.0, "doux", None),
    (0.8, "doux", (-16.0, (0.42, 0.9, -0.12), (-0.25, 0.85, -0.45))),
    (1.12, "doux", (-22.0, (0.38, 0.9, -0.22), (-0.3, 0.72, -0.62))),
    (1.3, "sec", (44.0, (0.2, -0.62, 0.72), (-0.12, -0.9, 0.42))),
    (1.7, "doux", (40.0, (0.24, -0.62, 0.7), (-0.1, -0.92, 0.38))),
    (2.3, "doux", None),
]
# Proportions : os -> (facteur de longueur, décalage). Épaules larges, bras longs,
# tête rentrée. S'applique au repos comme à toutes les images des gestes.
FORME = {
    "upperarm.l": (1.0, (0.17, 0.03, 0.0)), "upperarm.r": (1.0, (-0.17, 0.03, 0.0)),
    "lowerarm.l": (1.5, (0, 0, 0)), "lowerarm.r": (1.5, (0, 0, 0)),
    "wrist.l": (1.45, (0, 0, 0)), "wrist.r": (1.45, (0, 0, 0)),
    "upperleg.l": (1.0, (0.05, 0.0, 0.0)), "upperleg.r": (1.0, (-0.05, 0.0, 0.0)),
    "head": (0.85, (0.0, 0.03, 0.17)),
}
# Le dos voûté : tours ajoutés à l'os, en degrés autour de l'axe des épaules.
PENCHE = {"spine": 10.0, "chest": 8.0, "head": -16.0}

hasard = np.random.default_rng(60)


# --- Lecture et écriture d'un .glb ------------------------------------------------
TYPES = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
NOMBRE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, chemin):
        brut = open(chemin, "rb").read()
        n = struct.unpack("<I", brut[12:16])[0]
        self.g = json.loads(brut[20:20 + n])
        self.b = brut[28 + n:]

    def lire(self, i):
        a = self.g["accessors"][i]
        n, t = NOMBRE[a["type"]], np.dtype(TYPES[a["componentType"]])
        v = self.g["bufferViews"][a["bufferView"]]
        pas = v.get("byteStride", 0) or t.itemsize * n
        debut = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        r = np.ndarray((a["count"], n), t, self.b, debut, (pas, t.itemsize)).astype(float)
        return r / np.iinfo(t).max if a.get("normalized") else r


class Ecrit:
    def __init__(self):
        self.b, self.vues, self.acces = b"", [], []

    def vue(self, octets):
        self.b += b"\0" * (-len(self.b) % 4)
        self.vues.append({"buffer": 0, "byteOffset": len(self.b), "byteLength": len(octets)})
        self.b += octets
        return len(self.vues) - 1

    def acc(self, t, genre, code, bornes=False):
        t = np.asarray(t).astype(TYPES[code])
        a = {"bufferView": self.vue(t.tobytes()), "componentType": code, "count": len(t), "type": genre}
        if bornes:
            a["min"], a["max"] = [np.atleast_1d(f(t, axis=0)).astype(float).tolist() for f in (np.min, np.max)]
        self.acces.append(a)
        return len(self.acces) - 1


def matrice(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def produit(a, b):
    ax, ay, az, aw = np.moveaxis(np.asarray(a, float), -1, 0)
    bx, by, bz, bw = np.moveaxis(np.asarray(b, float), -1, 0)
    return np.stack([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
                     aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz], -1)


# --- Le squelette, aux nouvelles proportions --------------------------------------
source = Glb(os.path.join(GESTES, "Rig_Medium_Special.glb"))
noeuds = source.g["nodes"]
os_noms = [n["name"] for n in noeuds if "mesh" not in n and n["name"] != "Rig_Medium"]
rang = {n: i for i, n in enumerate(os_noms)}
parent = {noeuds[c]["name"]: n["name"] for n in noeuds for c in n.get("children", []) if n["name"] in rang}
repos = {}
for n in noeuds:
    if n["name"] in rang:
        t, q, s = [np.array(n.get(k, d), float) for k, d in (("translation", [0, 0, 0]), ("rotation", [0, 0, 0, 1]), ("scale", [1, 1, 1]))]
        repos[n["name"]] = [t, q, s]


def monde(pose):
    fait = {}

    def de(nom):
        if nom not in fait:
            t, q, s = pose[nom]
            m = np.eye(4)
            m[:3, :3] = matrice(q) * s
            m[:3, 3] = t
            fait[nom] = de(parent[nom]) @ m if nom in parent else m
        return fait[nom]
    return {n: de(n) for n in os_noms}


brut = monde(repos)
# FORME est écrite dans les axes de la créature : on la ramène dans ceux du parent.
decale = {n: np.linalg.inv(brut[parent[n]][:3, :3]) @ np.array(d) for n, (k, d) in FORME.items()}


def reformer(nom, t):
    if nom not in FORME:
        return t
    return np.asarray(t) * FORME[nom][0] + decale[nom]


def pencher(nom, q):
    if nom not in PENCHE:
        return q
    axe = np.linalg.inv(brut[nom][:3, :3]) @ np.array([1.0, 0, 0])
    a = np.radians(PENCHE[nom]) / 2
    return produit(q, np.r_[axe / np.linalg.norm(axe) * np.sin(a), np.cos(a)])


for n in os_noms:
    repos[n][0] = reformer(n, repos[n][0])
droit = monde(repos)  # la pose où l'on pose les blocs : bras en croix, dos droit
P = {n: droit[n][:3, 3] for n in os_noms}


# --- Les blocs ---------------------------------------------------------------------
blocs = []  # [os, sommets n×3×3 (triangles), matière]


def tour(v, cible):
    """La rotation qui amène l'axe Y sur « cible »."""
    c = np.asarray(cible, float) / np.linalg.norm(cible)
    a = np.array([0, 1.0, 0])
    x = np.cross(a, c)
    if np.linalg.norm(x) < 1e-6:
        return v * (1 if c[1] > 0 else -1)
    k = np.array([[0, -x[2], x[1]], [x[2], 0, -x[0]], [-x[1], x[0], 0]])
    return v @ (np.eye(3) + k + k @ k / (1 + a @ c)).T


def enveloppe(points):
    e = ConvexHull(points)
    t = points[e.simplices]
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    envers = (n * e.equations[:, :3]).sum(1) < 0
    t[envers] = t[envers][:, ::-1]
    return t


def caillou(os_, centre, rayons, points=26, matiere="roche", rugueux=0.13):
    d = hasard.normal(size=(points, 3))
    # Répartis, sinon une face énorme : on écarte les points trop proches.
    for _ in range(30):
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        e = d[:, None] - d[None]
        d += (e / (np.linalg.norm(e, axis=2, keepdims=True) ** 3 + 0.05)).sum(1) * 0.02
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    d *= 1 + hasard.uniform(-rugueux, rugueux, (points, 1))
    blocs.append([os_, enveloppe(d * np.array(rayons) + np.asarray(centre)), matiere])


def pointe(os_, pied, sens, longueur, largeur):
    a = np.arange(5) * 2 * np.pi / 5 + hasard.uniform(0, 1)
    bas = np.c_[np.cos(a), np.zeros(5), np.sin(a)] * largeur * hasard.uniform(0.8, 1.2, (5, 1))
    milieu = np.c_[np.cos(a + 0.5), np.zeros(5), np.sin(a + 0.5)] * largeur * 0.72
    milieu[:, 1] = longueur * hasard.uniform(0.32, 0.52, 5)
    bout = np.array([[hasard.uniform(-0.2, 0.2) * largeur, longueur, hasard.uniform(-0.2, 0.2) * largeur]])
    fond = np.array([[0, -0.35 * largeur, 0]])
    blocs.append([os_, enveloppe(tour(np.r_[bas, milieu, bout, fond], sens) + np.asarray(pied)), "pointe"])


V = lambda x, y, z: np.array([x, y, z], float)
# Le tronc : poitrine énorme, bosse du dos, ventre plus étroit, bassin.
caillou("chest", P["chest"] + V(0, 0.13, 0.02), (0.43, 0.29, 0.30), 40)
caillou("chest", P["chest"] + V(0.2, 0.17, 0.17), (0.2, 0.16, 0.13), 22)
caillou("chest", P["chest"] + V(-0.2, 0.17, 0.17), (0.2, 0.16, 0.13), 22)
caillou("chest", P["chest"] + V(0, 0.3, -0.13), (0.36, 0.2, 0.24), 32)
caillou("spine", P["spine"] + V(0, 0.09, 0.01), (0.24, 0.12, 0.19), 24)
caillou("spine", P["spine"] + V(0, 0.24, 0.02), (0.27, 0.12, 0.21), 24)
caillou("hips", P["hips"] + V(0, 0.1, 0), (0.29, 0.15, 0.21), 26)
caillou("spine", P["spine"] + V(0, 0.2, 0), (0.205, 0.26, 0.16), 24, "lave", 0.03)
# La tête, rentrée dans les épaules : crâne, arcade, mâchoire, deux yeux de braise.
caillou("head", P["head"] + V(0, 0.13, 0.09), (0.18, 0.18, 0.18), 28)
caillou("head", P["head"] + V(0, 0.2, 0.235), (0.17, 0.045, 0.065), 18)
caillou("head", P["head"] + V(0, 0.0, 0.19), (0.155, 0.075, 0.125), 20)
caillou("head", P["head"] + V(0, 0.09, 0.115), (0.15, 0.09, 0.155), 20, "lave", 0.03)
for x in (-0.076, 0.076):
    caillou("head", P["head"] + V(x, 0.135, 0.258), (0.042, 0.023, 0.024), 12, "oeil", 0.02)
for c, s in (("l", 1), ("r", -1)):
    ep, co, po, ma = P["upperarm." + c], P["lowerarm." + c], P["wrist." + c], P["hand." + c]
    caillou("upperarm." + c, ep + V(0.05 * s, 0.05, 0), (0.21, 0.19, 0.2), 28)
    caillou("upperarm." + c, (ep + co) / 2 + V(0.05 * s, 0, 0), (0.17, 0.115, 0.12), 22)
    caillou("upperarm." + c, co, (0.085, 0.085, 0.085), 18, "lave", 0.03)
    caillou("lowerarm." + c, (co + po) / 2 + V(0.02 * s, 0, 0), (0.2, 0.15, 0.155), 28)
    caillou("lowerarm." + c, po, (0.09, 0.09, 0.09), 18, "lave", 0.03)
    # Le poing, plus gros que la tête.
    caillou("hand." + c, ma + V(0.1 * s, -0.01, 0.0), (0.185, 0.165, 0.18), 30, "poing")
    for z in (-0.1, 0.0, 0.1):
        caillou("hand." + c, ma + V(0.25 * s, 0.03, z), (0.07, 0.075, 0.062), 16, "poing")
    caillou("hand." + c, ma + V(0.12 * s, 0.03, 0.17), (0.09, 0.06, 0.06), 16, "poing")
    ha, ge, ch = P["upperleg." + c], P["lowerleg." + c], P["foot." + c]
    caillou("upperleg." + c, (ha + ge) / 2 + V(0.01 * s, 0.02, 0.01), (0.145, 0.165, 0.155), 24)
    caillou("upperleg." + c, ge, (0.09, 0.09, 0.09), 16, "lave", 0.03)
    caillou("lowerleg." + c, (ge + ch) / 2 + V(0.01 * s, 0.0, 0.02), (0.14, 0.13, 0.15), 24)
    caillou("foot." + c, ch + V(0.01 * s, -0.075, 0.07), (0.15, 0.08, 0.2), 24)
    # Des pointes sur les épaules et les avant-bras.
    pointe("upperarm." + c, ep + V(0.02 * s, 0.17, -0.05), (0.35 * s, 1, -0.45), 0.34, 0.075)
    pointe("upperarm." + c, ep + V(0.15 * s, 0.14, -0.06), (0.9 * s, 1, -0.5), 0.27, 0.065)
    pointe("upperarm." + c, ep + V(0.1 * s, 0.14, 0.09), (0.7 * s, 1, 0.2), 0.2, 0.055)
    # Bras en croix, le dehors de l'avant-bras est en haut.
    pointe("lowerarm." + c, (co + po) / 2 + V(-0.05 * s, 0.11, -0.03), (-0.75 * s, 1, -0.25), 0.27, 0.06)
    pointe("lowerarm." + c, (co + po) / 2 + V(0.09 * s, 0.12, 0.0), (-0.65 * s, 1, 0.0), 0.2, 0.05)
# Deux rangs de pointes sur le dos, les plus longues au milieu.
for x, y, z, l in ((0, 0.42, -0.2, 0.52), (-0.16, 0.41, -0.18, 0.46), (0.17, 0.41, -0.18, 0.44), (-0.3, 0.33, -0.15, 0.36),
                   (0.31, 0.33, -0.15, 0.37), (-0.08, 0.28, -0.32, 0.42), (0.1, 0.27, -0.32, 0.45), (-0.24, 0.22, -0.28, 0.34),
                   (0.25, 0.22, -0.28, 0.33), (0.0, 0.08, -0.29, 0.3)):
    pointe("chest", P["chest"] + V(x, y, z), (x * 1.7, 0.55 + y, -0.45 + z * 0.8), l, 0.085)

print("%d blocs, %d triangles" % (len(blocs), sum(len(b[1]) for b in blocs)))


# --- Dépliage : chaque face de chaque bloc sur sa case --------------------------------
cases = []  # [bloc, triangles, u, v (en mètres)]
for ib, (_, tri, matiere) in enumerate(blocs):
    n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    axe = np.abs(n).argmax(1) * 2 + (n[np.arange(len(n)), np.abs(n).argmax(1)] > 0)
    for f in range(6):
        ici = np.nonzero(axe == f)[0]
        if len(ici):
            a, b = [k for k in range(3) if k != f // 2]
            cases.append([ib, ici, tri[ici][:, :, a], tri[ici][:, :, b]])


def ranger(echelle, marge=3):
    """Range les cases par hauteur, en lignes ; None si l'image est trop petite."""
    tailles = [(int(np.ptp(c[2]) * echelle) + 2 * marge + 1, int(np.ptp(c[3]) * echelle) + 2 * marge + 1) for c in cases]
    x = y = ligne = 0
    places = [None] * len(cases)
    for i in sorted(range(len(cases)), key=lambda k: -tailles[k][1]):
        l, h = tailles[i]
        if x + l > COTE:
            x, y, ligne = 0, y + ligne, 0
        if y + h > COTE or l > COTE:
            return None
        places[i] = (x + marge, y + marge)
        x += l
        ligne = max(ligne, h)
    return places


echelle = 400.0
while ranger(echelle) is None:
    echelle *= 0.985
places = ranger(echelle)
print("%.0f pixels par mètre du modèle" % echelle)
uv = [np.zeros((len(b[1]), 3, 2)) for b in blocs]
for (ib, ici, u, v), (x, y) in zip(cases, places):
    uv[ib][ici] = np.stack([(u - u.min()) * echelle + x, (v - v.min()) * echelle + y], -1)

# Chaque pixel sait où il est sur la créature : les fissures passent d'un bloc à l'autre.
place = np.zeros((COTE, COTE, 3))
genre = np.full((COTE, COTE), -1)
arete = np.ones((COTE, COTE))
GENRES = ["roche", "pointe", "poing", "lave", "oeil"]
for (os_, tri, matiere), coins in zip(blocs, uv):
    for t, a in zip(tri, coins):
        x0, y0 = np.floor(a.min(0)).astype(int) - 2
        x1, y1 = np.ceil(a.max(0)).astype(int) + 3
        d = (a[1, 1] - a[2, 1]) * (a[0, 0] - a[2, 0]) + (a[2, 0] - a[1, 0]) * (a[0, 1] - a[2, 1])
        if abs(d) < 1e-9:
            continue
        gx, gy = np.arange(x0, x1) + 0.5, (np.arange(y0, y1) + 0.5)[:, None]
        l0 = ((a[1, 1] - a[2, 1]) * (gx - a[2, 0]) + (a[2, 0] - a[1, 0]) * (gy - a[2, 1])) / d
        l1 = ((a[2, 1] - a[0, 1]) * (gx - a[2, 0]) + (a[0, 0] - a[2, 0]) * (gy - a[2, 1])) / d
        l2 = 1 - l0 - l1
        # Hauteur au bord opposé, en pixels : négative dehors, un peu de débord permis.
        cotes = [np.linalg.norm(a[(k + 1) % 3] - a[(k + 2) % 3]) for k in range(3)]
        loin = np.minimum(np.minimum(l0 * abs(d) / cotes[0], l1 * abs(d) / cotes[1]), l2 * abs(d) / cotes[2])
        yy, xx = np.nonzero(loin > -2.0)
        Y, X = np.clip(yy + y0, 0, COTE - 1), np.clip(xx + x0, 0, COTE - 1)
        dedans = loin[yy, xx] >= 0
        libre = dedans | (genre[Y, X] < 0)
        Y, X, yy, xx = Y[libre], X[libre], yy[libre], xx[libre]
        place[Y, X] = l0[yy, xx][:, None] * t[0] + l1[yy, xx][:, None] * t[1] + l2[yy, xx][:, None] * t[2]
        genre[Y, X] = GENRES.index(matiere)
        arete[Y, X] = np.clip(loin[yy, xx] / 5.0, 0, 1)


# --- L'image : roche noire et fissures de lave ---------------------------------------
def bruit(p, f, graine):
    r = np.random.default_rng(graine).random((32, 32, 32))
    c = p * f
    i = np.floor(c).astype(int)
    w = c - i
    w = w * w * (3 - 2 * w)
    s = 0
    for a in (0, 1):
        for b in (0, 1):
            for d in (0, 1):
                s = s + r[(i[..., 0] + a) % 32, (i[..., 1] + b) % 32, (i[..., 2] + d) % 32] \
                    * np.where(a, w[..., 0], 1 - w[..., 0]) * np.where(b, w[..., 1], 1 - w[..., 1]) \
                    * np.where(d, w[..., 2], 1 - w[..., 2])
    return s


def fente(p, f, graine):
    """Écart au bord entre les deux cellules les plus proches (Voronoï) : 0 sur une fissure."""
    r = np.random.default_rng(graine).random((32, 32, 32, 3))
    c = p * f
    i = np.floor(c).astype(int)
    d = []
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            for e in (-1, 0, 1):
                k = i + [a, b, e]
                d.append(np.linalg.norm(k + r[k[..., 0] % 32, k[..., 1] % 32, k[..., 2] % 32] - c, axis=-1))
    d = np.sort(np.stack(d), 0)[:2]
    return d[1] - d[0]


p = place / 1.9  # la hauteur de la créature vaut 1
trouble = np.stack([bruit(p, 9, g) for g in (1, 2, 3)], -1) * 0.07 + np.stack([bruit(p, 27, g) for g in (4, 5, 6)], -1) * 0.02
grandes, fines = fente(p + trouble, 4.6, 11), fente(p + trouble, 13, 12)
chaud = 0.4 + 0.8 * bruit(p, 4, 21)
poing, roc, epine = genre == 2, (genre == 0) | (genre == 2), genre == 1
chaud = np.where(poing, chaud * 1.7, chaud)
trait = np.clip(1 - grandes / (0.055 * chaud), 0, 1) ** 1.1
menu = np.clip(1 - fines / 0.045, 0, 1) * np.clip((bruit(p, 5, 22) - 0.45) * 4, 0, 1) * 0.55
halo = np.clip(1 - grandes / 0.26, 0, 1) ** 2 * 0.16 * chaud
lueur = np.where(roc, np.maximum(trait, menu) + halo, 0.0)
# Les pointes : froides au bout, rougies au pied.
lueur = np.where(epine, np.clip(1 - grandes / 0.05, 0, 1) * 0.55 * np.clip((bruit(p, 6, 23) - 0.4) * 4, 0, 1), lueur)
# Entre les blocs, le cœur en fusion.
# Une croûte sombre flotte dessus.
coeur = 0.95 * np.clip(1 - fines / 0.22, 0, 1) + 0.3 * bruit(p, 16, 24)
lueur = np.where(genre == 3, coeur, lueur)
lueur = np.where(genre == 4, 1.25, lueur)
lueur = np.clip(lueur, 0, 1.3)
emission = np.stack([np.clip(lueur * 2.0, 0, 1), np.clip(lueur * 1.35 - 0.18, 0, 1) ** 1.5 * 0.85, np.clip(lueur - 0.72, 0, 1) ** 1.6 * 0.75], -1)

grain = np.asarray(Image.open(os.path.join(ICI, "assets/matieres/roche.webp")).convert("L").resize((1024, 1024))).astype(float) / 255
grain /= np.asarray(Image.fromarray((grain * 255).astype("u1")).filter(ImageFilter.GaussianBlur(60))).astype(float) / 255 + 0.02
g = (place * 700).astype(int) % 1024
detail = (grain[g[..., 0], g[..., 1]] + grain[g[..., 1], g[..., 2]] + grain[g[..., 0], g[..., 2]]) / 3
teinte = np.where(epine[..., None], [0.115, 0.105, 0.11], [0.175, 0.155, 0.145])
fond = teinte * (np.clip(detail, 0.3, 1.9) ** 1.6 * (0.7 + 0.6 * bruit(p, 13, 31)))[..., None]
fond *= (1.0 + 0.5 * (1 - arete) * np.clip(bruit(p, 20, 32) * 1.6 - 0.3, 0, 1))[..., None]  # arêtes usées, plus claires
fond *= 1 - 0.6 * np.clip(1 - grandes / 0.15, 0, 1)[..., None] * roc[..., None]
fond = np.where((genre >= 3)[..., None], 0.05, fond)


def image(t):
    import io
    f = io.BytesIO()
    Image.fromarray((np.clip(t, 0, 1) * 255).astype("u1")).save(f, "JPEG", quality=90)
    return f.getvalue()


# --- Écriture ------------------------------------------------------------------------
e = Ecrit()
sommets = np.concatenate([b[1].reshape(-1, 3) for b in blocs])
normales = np.concatenate([np.repeat(np.cross(b[1][:, 1] - b[1][:, 0], b[1][:, 2] - b[1][:, 0]), 3, axis=0) for b in blocs])
normales /= np.maximum(np.linalg.norm(normales, axis=1, keepdims=True), 1e-12)
tenus = np.concatenate([np.full(len(b[1]) * 3, rang[b[0]]) for b in blocs])
liens = np.zeros((len(sommets), 4))
liens[:, 0] = tenus
poids = np.zeros((len(sommets), 4))
poids[:, 0] = 1
attributs = {
    "POSITION": e.acc(sommets, "VEC3", 5126, True), "NORMAL": e.acc(normales, "VEC3", 5126),
    "TEXCOORD_0": e.acc(np.concatenate([u.reshape(-1, 2) for u in uv]) / COTE, "VEC2", 5126),
    "JOINTS_0": e.acc(liens, "VEC4", 5121), "WEIGHTS_0": e.acc(poids, "VEC4", 5126),
}
inverses = e.acc(np.stack([np.linalg.inv(droit[n]).T.reshape(16) for n in os_noms]), "MAT4", 5126)
images = [{"name": n, "mimeType": "image/jpeg", "bufferView": e.vue(image(t))} for n, t in (("roche", fond), ("lave", emission))]

sortie = [{"name": n, "translation": repos[n][0].tolist(), "rotation": repos[n][1].tolist(), "scale": repos[n][2].tolist()} for n in os_noms]
for n in os_noms:
    enfants = [rang[c] for c in os_noms if parent.get(c) == n]
    if enfants:
        sortie[rang[n]]["children"] = enfants
corps = len(sortie)
racine = corps + 1
sortie += [{"name": "Infernal", "mesh": 0, "skin": 0},
           {"name": "Rig_Infernal", "children": [rang[n] for n in os_noms if n not in parent] + [corps]}]

animations = []


def quaternion(m):
    q = np.zeros(4)
    k = int(np.argmax([m[0, 0], m[1, 1], m[2, 2], np.trace(m)]))
    if k == 3:
        q[:] = m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], 1 + np.trace(m)
    else:
        i, j, l = k, (k + 1) % 3, (k + 2) % 3
        q[i], q[j], q[l] = 1 + 2 * m[i, i] - np.trace(m), m[j, i] + m[i, j], m[l, i] + m[i, l]
        q[3] = m[l, j] - m[j, l]
    return q / np.linalg.norm(q)


def entre(a, b, x):
    d = a @ b
    b, d = (-b, -d) if d < 0 else (b, d)
    o = np.arccos(min(d, 1.0))
    q = a + (b - a) * x if o < 1e-3 else (np.sin((1 - x) * o) * a + np.sin(x * o) * b) / np.sin(o)
    return q / np.linalg.norm(q)


def pose_du_coup(depart, dos, bras, avant_bras):
    """La pose « depart », dos penché et bras tournés vers les directions données."""
    pose = {n: [v.copy() for v in depart[n]] for n in os_noms}

    def tourner(nom, m):  # m : rotation dans les axes de la créature
        g = monde(pose)
        ici, p_ = g[nom][:3, :3], g[parent[nom]][:3, :3]
        pose[nom][1] = quaternion(np.linalg.inv(p_) @ m @ ici)

    def viser(nom, enfant, sens):
        g = monde(pose)
        tourner(nom, vers(g[enfant][:3, 3] - g[nom][:3, 3], sens))
    for nom, part in (("spine", 0.45), ("chest", 0.55), ("head", -0.5)):
        a = np.radians(dos * part)
        tourner(nom, np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]]))
    for c, s in (("l", 1), ("r", -1)):
        viser("upperarm." + c, "lowerarm." + c, np.array(bras) * [s, 1, 1])
        viser("lowerarm." + c, "wrist." + c, np.array(avant_bras) * [s, 1, 1])
    return pose


def vers(a, b):
    """La plus petite rotation qui amène la direction a sur b."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    x = np.cross(a, b)
    k = np.array([[0, -x[2], x[1]], [x[2], 0, -x[0]], [-x[1], x[0], 0]])
    return np.eye(3) + k + k @ k / (1 + a @ b)


def pose_de_repos():
    fichier, clip = CLIPS["Repos"]
    s = Glb(os.path.join(GESTES, "Rig_Medium_%s.glb" % fichier))
    pose = {n: [v.copy() for v in repos[n]] for n in os_noms}
    a = next(x for x in s.g["animations"] if x["name"] == clip)
    for c in a["channels"]:
        os_, quoi = s.g["nodes"][c["target"]["node"]]["name"], c["target"]["path"]
        if os_ in rang:
            v = s.lire(a["samplers"][c["sampler"]]["output"])[0]
            pose[os_][{"translation": 0, "rotation": 1, "scale": 2}[quoi]] = \
                reformer(os_, v) if quoi == "translation" else pencher(os_, v) if quoi == "rotation" else v
    return pose


depart = pose_de_repos()
cles = [(t, allure, depart if reste is None else pose_du_coup(depart, *reste)) for t, allure, reste in COUP]
instants = np.arange(0, COUP[-1][0] + 1e-6, 1 / 30)
suite = []
for t in instants:
    k = max(i for i in range(len(cles)) if cles[i][0] <= t + 1e-9)
    if k == len(cles) - 1:
        suite.append(cles[k][2])
        continue
    x = (t - cles[k][0]) / (cles[k + 1][0] - cles[k][0])
    x = x ** 2.2 if cles[k + 1][1] == "sec" else x * x * (3 - 2 * x)
    suite.append({n: [None, entre(cles[k][2][n][1], cles[k + 1][2][n][1], x)] for n in os_noms})
temps_coup = e.acc(instants, "SCALAR", 5126, True)
echantillons, canaux = [], []
for n in os_noms:
    for quoi, genre_, v in (("rotation", "VEC4", [p_[n][1] for p_ in suite]), ("translation", "VEC3", [depart[n][0]] * len(suite)),
                            ("scale", "VEC3", [depart[n][2]] * len(suite))):
        echantillons.append({"input": temps_coup, "interpolation": "LINEAR", "output": e.acc(np.array(v), genre_, 5126)})
        canaux.append({"sampler": len(echantillons) - 1, "target": {"node": rang[n], "path": quoi}})
animations.append({"name": "Ecrase", "samplers": echantillons, "channels": canaux})

for nom, (fichier, clip) in CLIPS.items():
    s = Glb(os.path.join(GESTES, "Rig_Medium_%s.glb" % fichier))
    a = next(x for x in s.g["animations"] if x["name"] == clip)
    echantillons, canaux, temps = [], [], {}
    for c in a["channels"]:
        os_ = s.g["nodes"][c["target"]["node"]]["name"]
        quoi = c["target"]["path"]
        if os_ not in rang or quoi == "weights":
            continue
        q = a["samplers"][c["sampler"]]
        valeurs = s.lire(q["output"])
        if quoi == "translation":
            valeurs = np.array([reformer(os_, v) for v in valeurs])
        elif quoi == "rotation":
            valeurs = np.array([pencher(os_, v) for v in valeurs])
        if q["input"] not in temps:
            temps[q["input"]] = e.acc(s.lire(q["input"])[:, 0], "SCALAR", 5126, True)
        echantillons.append({"input": temps[q["input"]], "interpolation": q.get("interpolation", "LINEAR"),
                             "output": e.acc(valeurs, "VEC4" if quoi == "rotation" else "VEC3", 5126)})
        canaux.append({"sampler": len(echantillons) - 1, "target": {"node": rang[os_], "path": quoi}})
    animations.append({"name": nom, "samplers": echantillons, "channels": canaux})

g = {
    "asset": {"version": "2.0", "generator": "outils/fabriquer_infernal.py"},
    "extensionsUsed": ["KHR_materials_emissive_strength"],
    "scene": 0, "scenes": [{"nodes": [racine]}], "nodes": sortie,
    "meshes": [{"name": "Infernal", "primitives": [{"attributes": attributs, "material": 0}]}],
    "skins": [{"joints": list(range(len(os_noms))), "inverseBindMatrices": inverses, "skeleton": rang["root"]}],
    "materials": [{"name": "infernal", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.95},
                   "emissiveTexture": {"index": 1}, "emissiveFactor": [1, 1, 1],
                   "extensions": {"KHR_materials_emissive_strength": {"emissiveStrength": 2.0}}}],
    "textures": [{"source": 0, "sampler": 0}, {"source": 1, "sampler": 0}], "samplers": [{"magFilter": 9729, "minFilter": 9987}],
    "images": images, "animations": animations, "accessors": e.acces, "bufferViews": e.vues, "buffers": [{"byteLength": len(e.b)}],
}
os.makedirs(os.path.dirname(SORTIE), exist_ok=True)
j = json.dumps(g, separators=(",", ":")).encode()
j += b" " * (-len(j) % 4)
e.b += b"\0" * (-len(e.b) % 4)
with open(sys.argv[1] if len(sys.argv) > 1 else SORTIE, "wb") as f:
    f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(e.b)) + struct.pack("<I4s", len(j), b"JSON") + j
            + struct.pack("<I4s", len(e.b), b"BIN\0") + e.b)
print("écrit : %.0f ko" % ((28 + len(j) + len(e.b)) / 1024))
