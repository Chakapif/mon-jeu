"""Fabrique le relief, les matières et les pièces du labyrinthe.

    python3 -I outils/mondes/labyrinthe.py relief
    python3 -I outils/mondes/labyrinthe.py pieces
    python3 -I outils/mondes/labyrinthe.py images <dossier des originaux>

Le plan (cases, hauteurs) est lu dans scripts/bdd/data/mondes/labyrinthe/monde.json.
Les pièces sont bâties bloc par bloc, sans matière : labyrinthe/decor.gd pose la pierre.
La couleur d'un point assombrit les joints et le pied des murs.
"""
import io
import json
import math
import os
import struct
import sys

import numpy as np
from PIL import Image

RACINE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(RACINE, "outils/mondes"))
from images import ecrire_matieres, ecrire_relief  # noqa: E402
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from chemins_surs import verifier_chemins  # noqa: E402

MONDE = json.load(open(RACINE + "/scripts/bdd/data/mondes/labyrinthe/monde.json"))
PLAN = MONDE["plan"]
SORTIE = RACINE + "/assets/lieux/labyrinthe/"
SOL, PAS = PLAN["sol_m"], PLAN["pas_m"]
DEMI_X, DEMI_Z = PLAN["large"] * PAS / 2, PLAN["long"] * PAS / 2
TERRASSE = SOL + PLAN["terrasse_m"]
BAS_RAMPE, HAUT_RAMPE = DEMI_Z + 4.0, DEMI_Z + 4.0 + PLAN["rampe_m"]


# --- bruit ---------------------------------------------------------------------------

def bruit(forme, echelle, graine, octaves=4):
    """Bruit lisse, à peu près de -1 à 1 ; « echelle » : pixels d'une tache."""
    rng = np.random.default_rng(graine)
    total, poids = np.zeros(forme), 0.0
    y, x = np.mgrid[0:forme[0], 0:forme[1]].astype(float)
    for o in range(octaves):
        e = echelle / 2 ** o
        g = rng.uniform(-1, 1, (int(forme[0] / e) + 3, int(forme[1] / e) + 3))
        i, j = (y / e).astype(int), (x / e).astype(int)
        u, v = y / e - i, x / e - j
        u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
        a = g[i, j] * (1 - v) + g[i, j + 1] * v
        b = g[i + 1, j] * (1 - v) + g[i + 1, j + 1] * v
        total += (a * (1 - u) + b * u) / 2 ** o
        poids += 1 / 2 ** o
    return total / poids * 1.6


def lisse(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def rectangle(x, z, cx, cz, dx, dz):
    """Distance au bord d'un rectangle ; négative dedans."""
    a, b = np.abs(x - cx) - dx, np.abs(z - cz) - dz
    return np.hypot(np.maximum(a, 0), np.maximum(b, 0)) + np.minimum(np.maximum(a, b), 0)


# --- le relief -------------------------------------------------------------------------

def relief():
    n = int(MONDE["terrain"]["cote_m"] / MONDE["terrain"]["pas_m"]) + 1
    z, x = np.mgrid[0:n, 0:n].astype(float) - (n - 1) / 2
    enclos = rectangle(x, z, 0, 0, DEMI_X + 3, DEMI_Z + 4)
    parvis = rectangle(x, z, 0, -DEMI_Z - 25, 24, 24)
    rampe = rectangle(x, z, 0, (BAS_RAMPE + HAUT_RAMPE) / 2, 7, (HAUT_RAMPE - BAS_RAMPE) / 2 + 4)
    terrasse = rectangle(x, z, 0, HAUT_RAMPE + 14, 17, 14)
    bord = np.minimum(np.minimum(enclos, parvis), np.minimum(rampe, terrasse))
    pente = np.clip((z - BAS_RAMPE) / (HAUT_RAMPE - BAS_RAMPE), 0, 1)
    dedans = SOL + (TERRASSE - SOL) * pente
    gros, fin = bruit((n, n), 34, 5), bruit((n, n), 7, 6)
    # Autour : un ourlet de roche, puis la falaise jusqu'à la mer, par marches.
    ourlet = 5.0 + gros * 3.0
    chute = np.clip((bord - ourlet) / (13 + gros * 5), 0, 1)
    marche = np.floor(chute * 4) / 4 + lisse(0.45, 1.0, (chute * 4) % 1) / 4
    h = dedans + (bord > 0) * (lisse(0, 5, bord) * (gros * 1.6 + fin * 0.7))
    h = h * (1 - marche) + (-13.0 + gros * 2) * marche + fin * 1.1 * lisse(0, 3, bord) * (1 - chute * 0.6)
    # Quelques récifs au large.
    recif = lisse(0.62, 0.95, bruit((n, n), 26, 9, 3)) * lisse(34, 44, bord) * lisse(150, 135, np.maximum(abs(x), abs(z)))
    h += recif * 17
    h = np.where(bord <= 0, dedans, h)
    ecrire_relief(RACINE + "/assets/mondes/labyrinthe/relief.exr", h)

    # Les pavés s'effacent par plaques sous le sable ; l'herbe sèche borde l'enclos.
    usure = bruit((n, n), 9, 21) * 0.75 + bruit((n, n), 3, 22, 2) * 0.35
    paves = lisse(1.0, -1.0, bord) * lisse(-0.55, 0.15, usure + 0.32)
    jardin = PLAN["salles"]["jardin"]
    cx = (jardin[0] + jardin[2] / 2) * PAS - DEMI_X
    cz = (jardin[1] + jardin[3] / 2) * PAS - DEMI_Z
    paves *= lisse(-1, 1, rectangle(x, z, cx, cz, jardin[2] * PAS / 2 - 1.4, jardin[3] * PAS / 2 - 1.4))
    dy, dx = np.gradient(h)
    roche = lisse(0.7, 1.3, np.hypot(dx, dy)) * (bord > 0)
    herbe = lisse(0.5, 2.5, bord) * lisse(-0.35, 0.35, gros + fin * 0.5) * (1 - roche) * (h > 2)
    ecrire_matieres(RACINE + "/assets/mondes/labyrinthe/matieres.png", paves, roche, herbe, np.zeros_like(h))
    print("relief %d x %d, de %.1f à %.1f m, sol %.1f, terrasse %.1f" % (n, n, h.min(), h.max(), SOL, TERRASSE))


# --- les pièces -----------------------------------------------------------------------

def ecrire_glb(nom, doc, corps):
    texte = json.dumps(doc).encode()
    texte += b" " * (-len(texte) % 4)
    corps += b"\0" * (-len(corps) % 4)
    with open(SORTIE + nom + ".glb", "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(texte) + len(corps)) + struct.pack("<I4s", len(texte), b"JSON") + texte
                + struct.pack("<I4s", len(corps), b"BIN\0") + corps)


class Tas:
    def __init__(self):
        self.p, self.n, self.u, self.c, self.i, self.total = [], [], [], [], [], 0

    def grille(self, points, uv, ombre):
        """Une nappe de points (lignes, colonnes, 3), vue de face côté u × v."""
        m, k = points.shape[:2]
        du, dv = np.gradient(points, axis=1), np.gradient(points, axis=0)
        normales = np.cross(du, dv)
        normales /= np.maximum(np.linalg.norm(normales, axis=2, keepdims=True), 1e-6)
        a = (np.arange(m - 1)[:, None] * k + np.arange(k - 1)).ravel() + self.total
        # Godot et glTF : la face visible tourne dans le sens inverse des aiguilles.
        self.i.append(np.stack([a, a + 1, a + k + 1, a, a + k + 1, a + k], 1).ravel())
        self.p.append(points.reshape(-1, 3)); self.n.append(normales.reshape(-1, 3))
        ombre = np.asarray(ombre, float)
        if ombre.ndim == 2:  # un gris : même valeur pour les trois couleurs
            ombre = np.repeat(ombre[..., None], 3, 2)
        self.u.append(uv.reshape(-1, 2)); self.c.append(ombre.reshape(-1, 3)); self.total += m * k

    def ecrire(self, nom):
        p, n, u = (np.concatenate(x).astype("<f4") for x in (self.p, self.n, self.u))
        c = np.clip(np.concatenate(self.c), 0, 1)
        c = (np.concatenate([c, np.ones_like(c[:, :1])], 1) * 255).astype("u1")
        i = np.concatenate(self.i).astype("<u4")
        morceaux, vues, corps = [p, n, u, c, i], [], b""
        for m in morceaux:
            vues.append({"buffer": 0, "byteOffset": len(corps), "byteLength": m.nbytes})
            corps += m.tobytes()
        acces = [dict(bufferView=k, componentType=t, count=len(m) if k < 4 else m.size, type=g) for k, (m, t, g) in
                 enumerate(zip(morceaux, [5126, 5126, 5126, 5121, 5125], ["VEC3", "VEC3", "VEC2", "VEC4", "SCALAR"]))]
        acces[0].update(min=p.min(0).tolist(), max=p.max(0).tolist())
        acces[3]["normalized"] = True
        doc = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": nom}],
               "meshes": [{"name": nom, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2, "COLOR_0": 3}, "indices": 4}]}],
               "buffers": [{"byteLength": len(corps)}], "bufferViews": vues, "accessors": acces}
        ecrire_glb(nom, doc, corps)
        print("%-12s %6d triangles" % (nom, i.size // 3))


TUILE = 2.6     # m couverts par une image de pierre
JOINT = 0.17    # m de creux entre deux blocs


def face(tas, origine, droite, haut, large, long, rng, fin=True, ton=1.0, pied=None, travers=0.0):
    """Un bloc vu de face : bords rentrés, surface bosselée. droite × haut sort du mur.
    « travers » : de combien ses coins rentrent au plus, chacun au hasard (m)."""
    origine, droite, haut = (np.array(v, float) for v in (origine, droite, haut))
    dehors = np.cross(droite, haut)
    b = min(0.09, large * 0.2, long * 0.2)
    us = [0, b, large / 3, large * 2 / 3, large - b, large] if fin else [0, b, large - b, large]
    vs = [0, b, long / 2, long - b, long] if fin else [0, b, long - b, long]
    U, V = np.meshgrid(us, vs)
    creux = np.zeros_like(U); creux[[0, -1]] = 1; creux[:, [0, -1]] = 1
    bosse = rng.uniform(-0.035, 0.075, U.shape) + rng.uniform(-0.05, 0.10)
    # Un bloc n'est jamais bien droit.
    U = U + (1 - creux) * rng.uniform(-0.03, 0.03, U.shape); V = V + (1 - creux) * rng.uniform(-0.03, 0.03, U.shape)
    if travers:
        s, t = U / large, V / long
        g, d, b_, h_ = (rng.uniform(0, travers, 2) for _ in range(4))
        U = U + (1 - s) * (g[0] * (1 - t) + g[1] * t) - s * (d[0] * (1 - t) + d[1] * t)
        V = V + (1 - t) * (b_[0] * (1 - s) + b_[1] * s) - t * (h_[0] * (1 - s) + h_[1] * s)
        bosse = bosse + rng.uniform(-0.05, 0.10)
    D = np.where(creux > 0, -JOINT, bosse)
    P = origine + U[..., None] * droite + V[..., None] * haut + D[..., None] * dehors
    uv = np.stack([U, long - V], 2) / TUILE + rng.uniform(0, 1, 2)
    ombre = np.where(creux > 0, 0.22, ton * rng.uniform(0.82, 1.0))
    if pied is not None:
        ombre = ombre * (0.55 + 0.45 * np.clip((P[..., 1] - pied) / 1.1, 0, 1))
    # Aucune pierre n'a tout à fait la couleur de sa voisine.
    tas.grille(P, uv, ombre[..., None] * np.array([1.0, rng.uniform(0.92, 1.0), rng.uniform(0.80, 1.0)]))


def fond(tas, origine, droite, haut, large, long):
    """Le noir derrière les joints."""
    origine, droite, haut = (np.array(v, float) for v in (origine, droite, haut))
    U, V = np.meshgrid([0, large], [0, long])
    P = origine + U[..., None] * droite + V[..., None] * haut - (JOINT + 0.01) * np.cross(droite, haut)
    tas.grille(P, np.stack([U, V], 2) / TUILE, np.full(U.shape, 0.10))


def rangs(rng, haut, mini, maxi):
    """Des assises de hauteurs inégales qui font « haut » en tout."""
    h = []
    while sum(h) < haut:
        h.append(rng.uniform(mini, maxi))
    h = np.array(h) * haut / sum(h)
    return np.concatenate([[0], np.cumsum(h)])


def mur(nom, graine, long, haut, epais, ruine=0.25):
    rng, tas = np.random.default_rng(graine), Tas()
    ys = rangs(rng, haut, 1.15, 2.3)
    for cote in (1, -1):
        fond(tas, (-cote * long / 2, 0, cote * epais / 2), (cote, 0, 0), (0, 1, 0), long, haut - ruine - 0.3)
    for k in range(len(ys) - 1):
        for cote in (1, -1):
            x = -long / 2 - rng.uniform(0, 0.9)
            while x < long / 2 - 0.05:
                l = rng.uniform(1.5, 3.9)
                a, b = max(x, -long / 2), min(x + l, long / 2)
                x += l
                if b - a < 0.25:
                    continue
                h = ys[k + 1] - ys[k] - (rng.uniform(0, ruine) if k == len(ys) - 2 else 0)
                o = (a, ys[k], epais / 2) if cote > 0 else (b, ys[k], -epais / 2)
                face(tas, o, (cote, 0, 0), (0, 1, 0), b - a, h, rng, True, rng.uniform(0.68, 1.0), 0.0, 0.10)
                if k == len(ys) - 2:  # le dessus, un demi-mur par côté
                    o = (a, ys[k] + h - JOINT, epais / 2 - JOINT) if cote > 0 else (b, ys[k] + h - JOINT, -epais / 2 + JOINT)
                    face(tas, o, (cote, 0, 0), (0, 0, -cote), b - a, epais / 2, rng, False, 1.0)
    tas.ecrire(nom)


def pilier(nom, graine, cote, haut, large_rang=(1.1, 1.7), chapeau=True, parts=1, dessous=False):
    rng, tas = np.random.default_rng(graine), Tas()
    ys, d = rangs(rng, haut, *large_rang), cote / 2
    for k in range(len(ys) - 1):
        for dx, dz in ((1, 0), (0, 1), (-1, 0), (0, -1)):
            droite = np.array([dz, 0, -dx], float)
            depart = np.array([dx, 0, dz], float) * d - droite * d + [0, ys[k], 0]
            coupes = np.concatenate([[0], np.sort(rng.uniform(0.25, 0.75, parts - 1)) if parts == 2 else np.arange(1, parts) / parts + rng.uniform(-0.06, 0.06, parts - 1), [1]]) * cote
            for a, b in zip(coupes, coupes[1:]):
                face(tas, depart + droite * a, droite, (0, 1, 0), b - a, ys[k + 1] - ys[k], rng, False, rng.uniform(0.75, 1.0), 0.0)
    if dessous:
        face(tas, (-d + JOINT, JOINT, -d + JOINT), (1, 0, 0), (0, 0, 1), cote - 2 * JOINT, cote - 2 * JOINT, rng, False, 0.6)
    if chapeau:
        face(tas, (-d + JOINT, haut - JOINT, d - JOINT), (1, 0, 0), (0, 0, -1), cote - 2 * JOINT, cote - 2 * JOINT, rng, False)
    tas.ecrire(nom)


def tournee(tas, profil, segments=20, usure=0.0, graine=0, tuile=TUILE):
    """Un profil [(rayon, hauteur, ombre)…] tourné autour de la verticale."""
    a = np.linspace(0, 2 * math.pi, segments + 1)
    r, y, o = (np.array([p[k] for p in profil], float) for k in range(3))
    long = np.concatenate([[0], np.cumsum(np.hypot(np.diff(r), np.diff(y)))])
    rng = np.random.default_rng(graine)
    tremble = rng.uniform(-usure, usure, (len(profil), segments)); tremble = np.concatenate([tremble, tremble[:, :1]], 1)
    R = r[:, None] + tremble * (r[:, None] > 0.01)
    P = np.stack([np.sin(a) * R, np.broadcast_to(y[:, None], R.shape), np.cos(a) * R], 2)
    uv = np.stack(np.broadcast_arrays(a * r.max() / tuile, -long[:, None] / tuile), 2)
    tas.grille(P, uv, np.broadcast_to(o[:, None], R.shape))


def pieces():
    e, h = PLAN["epais_m"], PLAN["haut_m"]
    entre = PAS - (e + 0.6) + 0.3
    for k in range(3):
        mur("mur-%d" % (k + 1), 40 + k, entre, h, e)
    pilier("pilier", 50, e + 0.6, h + 0.7)
    pilier("tour", 60, 7.0, PLAN["tour_m"], (1.2, 2.2), True, 4)
    pilier("socle", 61, 0.86, 1.35, (0.35, 0.65))
    global JOINT
    JOINT = 0.05  # de petites pièces, taillées de près
    pilier("margelle", 62, 1.0, 0.55, (0.5, 0.6), dessous=True)
    # La colonne de Cnossos : plus large en haut qu'en bas, un coussin noir, une dalle.
    fut = [(0.62, 0.0, 0.5), (0.62, 0.24, 0.6), (0.40, 0.26, 0.4)] + [(0.40 + 0.13 * t, 0.26 + 4.5 * t, 0.75 + 0.25 * t) for t in np.linspace(0, 1, 6)]
    t = Tas(); tournee(t, fut, 20, 0.008, 1); t.ecrire("colonne-fut")
    t = Tas(); tournee(t, [(0.53, 4.76, 0.5), (0.62, 4.80, 0.8), (0.60, 4.88, 0.5), (0.80, 5.04, 0.9), (0.86, 5.20, 1), (0.78, 5.36, 0.8), (0.60, 5.42, 0.4)], 20, 0.0, 2); t.ecrire("colonne-coussin")
    rng, t = np.random.default_rng(3), Tas()
    for dx, dz in ((1, 0), (0, 1), (-1, 0), (0, -1)):
        droite = np.array([dz, 0, -dx], float)
        face(t, np.array([dx, 0, dz]) * 0.88 - droite * 0.88 + [0, 5.42, 0], droite, (0, 1, 0), 1.76, 0.42, rng, False)
    face(t, (-0.84, 5.80, 0.84), (1, 0, 0), (0, 0, -1), 1.68, 1.68, rng, False)
    face(t, (-0.84, 5.46, -0.84), (1, 0, 0), (0, 0, 1), 1.68, 1.68, rng, False, 0.6); t.ecrire("colonne-dalle")
    coffret(); gravats()
    t = Tas(); tournee(t, [(0.0, 0.02, 0.4), (0.5, 0.0, 0.5), (0.95, 0.25, 0.8), (1.25, 0.7, 1), (1.32, 0.78, 1), (1.2, 0.80, 0.8), (1.0, 0.55, 0.35), (0.0, 0.35, 0.2)], 24, 0.01, 4); t.ecrire("vasque")


def coffret():
    """Un coffre de bronze : une cuve et son couvercle débordant."""
    rng, t = np.random.default_rng(8), Tas()
    for x, z, bas, haut in ((1.20, 0.76, 0.0, 0.60), (1.32, 0.88, 0.58, 0.78)):
        for dx, dz in ((1, 0), (0, 1), (-1, 0), (0, -1)):
            droite, large = np.array([dz, 0, -dx], float), z if dx else x
            depart = np.array([dx * x / 2, bas, dz * z / 2]) - droite * large / 2
            for k in range(3 if large > 0.9 else 2):
                l = large / (3 if large > 0.9 else 2)
                face(t, depart + droite * k * l, droite, (0, 1, 0), l, haut - bas, rng, False)
        face(t, (-x / 2 + .04, haut - .04, z / 2 - .04), (1, 0, 0), (0, 0, -1), x - .08, z - .08, rng, False)
        face(t, (-x / 2 + .04, bas + .04, -z / 2 + .04), (1, 0, 0), (0, 0, 1), x - .08, z - .08, rng, False, 0.5)
    t.ecrire("coffret")


def gravats():
    """Une poignée d'éclats tombés des murs."""
    rng, t = np.random.default_rng(9), Tas()
    for k in range(7):
        r = rng.uniform(0.07, 0.30) if k else 0.42
        a = np.linspace(0, 2 * math.pi, 8)
        forme = rng.uniform(0.75, 1.15, (4, 7)); forme = np.concatenate([forme, forme[:, :1]], 1)
        rayon = np.array([0.0, 0.85, 1.0, 0.0])[:, None] * forme * r
        y = np.array([0.72, 0.60, 0.0, -0.3])[:, None] * r + rng.uniform(-0.1, 0.1, (4, 1)) * r
        ou = np.array([rng.uniform(-1.5, 1.5), 0, rng.uniform(-0.5, 0.5)]) * (1 if k else 0.3)
        P = np.stack([np.sin(-a) * rayon * rng.uniform(1.0, 1.5), np.broadcast_to(y, rayon.shape), np.cos(-a) * rayon], 2) + ou
        ombre = np.broadcast_to(np.array([1.0, 0.9, 0.35, 0.2])[:, None], rayon.shape) * rng.uniform(0.6, 0.95)
        t.grille(P, np.stack(np.broadcast_arrays(a * r / TUILE * 2, y / TUILE), 2) + rng.uniform(0, 1, 2), ombre)
    t.ecrire("gravats")


# --- les images ------------------------------------------------------------------------

def lire_hdr(chemin):
    """Une image .hdr (RGBE compressé par lignes) : Pillow ne la lit pas."""
    o = open(chemin, "rb").read()
    k = o.index(b"\n\n") + 2
    fin = o.index(b"\n", k)
    haut, large = int(o[k:fin].split()[1]), int(o[k:fin].split()[3])
    k, lignes = fin + 1, np.zeros((haut, 4, large), "u1")
    for y in range(haut):
        k += 4
        for c in range(4):
            x = 0
            while x < large:
                n = o[k]
                if n > 128:
                    lignes[y, c, x:x + n - 128] = o[k + 1]; x += n - 128; k += 2
                else:
                    lignes[y, c, x:x + n] = np.frombuffer(o, "u1", n, k + 1); x += n; k += n + 1
    e = lignes[:, 3].astype(float)
    return (lignes[:, :3].transpose(0, 2, 1) + 0.5) * np.where(e > 0, 2.0 ** (e - 136), 0)[..., None]


def images(originaux):
    def image(source, nom, cote=1024, qualite=86):
        Image.open(source).convert("RGB").resize((cote, cote), Image.LANCZOS).save(SORTIE + nom + ".webp", quality=qualite, method=6)
    for source, nom in (("dense_sand", "sable"), ("cobblestone_floor_08", "paves")):
        image("%s/%s/%s_Diffuse.jpg" % (originaux, source, source), nom)
        image("%s/%s/%s_nor_gl.jpg" % (originaux, source, source), nom + "_relief", 1024, 90)
    image(originaux + "/gres-clair/gres-clair_couleur.jpg", "gres")
    image(originaux + "/gres-clair/gres-clair_relief.jpg", "gres_relief", 1024, 90)
    for nom, sortie in (("marble_bust_01", "buste"), ("bull_head", "taureau"), ("antique_ceramic_vase_01", "vase")):
        embarquer(originaux, nom, sortie)
    ciel = lire_hdr(originaux + "/ciel.hdr")
    print("ciel %s, médiane %.3f, maximum %.0f" % (ciel.shape, np.median(ciel), ciel.max()))
    # Le soleil est une lumière à part : ici, le ciel seul, ramené entre 0 et 1.
    # Sombre et saturé : c'est la fin du jour, et le monde se lit contre lui.
    gris = ciel.mean(2, keepdims=True)
    # Près du soleil, la couleur d'origine suffit : poussée, elle vire au jaune cru.
    pousse = 1 + 0.75 * np.clip(1 - gris / np.percentile(gris, 95), 0, 1)
    ciel = np.maximum(gris + (ciel - gris) * pousse, gris * 0.25)
    # On assombrit la clarté, pas chaque couleur : la teinte reste juste.
    clair = 1 - np.exp(-gris / np.percentile(gris, 97) * 0.72)
    ciel = ciel / np.maximum(gris, 1e-6) * clair
    trop = np.maximum(ciel.max(2, keepdims=True), 1)
    ciel = ciel / trop + (1 - 1 / trop) * 0.55 * np.array([1.0, 0.86, 0.66])
    vue = np.where(ciel <= 0.0031308, ciel * 12.92, 1.055 * ciel ** (1 / 2.4) - 0.055)
    Image.fromarray((np.clip(vue, 0, 1) * 255).astype("u1")).save(SORTIE + "ciel.webp", quality=88, method=6)


def embarquer(dossier, nom, sortie, cote=512):
    """Un modèle Poly Haven (.gltf, .bin, images) en un seul .glb aux images réduites."""
    base = "%s/%s/" % (dossier, nom)
    verifier_chemins(base + nom + ".gltf", base)
    doc = json.load(open(base + nom + ".gltf"))
    corps = open(base + doc["buffers"][0]["uri"], "rb").read()
    corps += b"\0" * (-len(corps) % 4)
    for image in doc["images"]:
        flux = io.BytesIO()
        Image.open(base + image.pop("uri")).convert("RGB").resize((cote, cote), Image.LANCZOS).save(flux, "JPEG", quality=90)
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(corps), "byteLength": flux.tell()})
        image.update(bufferView=len(doc["bufferViews"]) - 1, mimeType="image/jpeg")
        corps += flux.getvalue(); corps += b"\0" * (-len(corps) % 4)
    doc["buffers"] = [{"byteLength": len(corps)}]
    ecrire_glb(sortie, doc, corps)


if __name__ == "__main__":
    quoi = sys.argv[1] if len(sys.argv) > 1 else ""
    if quoi == "relief":
        relief()
    elif quoi == "pieces":
        pieces()
    elif quoi == "images" and len(sys.argv) > 2:
        images(sys.argv[2])
    else:
        print(__doc__)
