#!/usr/bin/env python3
"""taille_de_pierre.py : ce que partagent les décors taillés pierre par pierre.

Une pierre aux arêtes cassées, une nappe courbe, une forme tournée, et l'écriture du .glb
(numpy et scipy seulement). S'en servent pont_pierre.py, arene_vide.py et lance_orage.py. Les fichiers
n'ont ni image ni couleur unie : chaque pierre a sa teinte (couleur des sommets), et le jeu y
pose la vraie roche déjà dans assets/matieres (scripts/lieux/matieres_pierre.gd).
"""
import json
import math
import os
import struct

import numpy as np
from scipy.spatial import ConvexHull

R = np.random.default_rng(11)   # chaque outil y met le sien
MOUILLE = True                  # la pierre est verte au ras de l'eau


# --- Une pierre ---------------------------------------------------------------------
class Tas:
    """Tous les triangles d'une matière."""

    def __init__(self):
        self.p, self.n, self.u, self.c, self.i = [], [], [], [], []
        self.total = 0

    def ajouter(self, p, n, u, c, i):
        self.p.append(np.asarray(p, float))
        self.n.append(np.asarray(n, float))
        self.u.append(np.asarray(u, float))
        self.c.append(np.asarray(c, float))
        self.i.append(np.asarray(i, int) + self.total)
        self.total += len(p)


def _gabarit():
    """Une boîte aux arêtes cassées : 24 sommets, 44 triangles."""
    faces, sommets = [], []
    for axe in range(3):
        for sens in (-1, 1):
            a, b = (axe + 1) % 3, (axe + 2) % 3
            coins = []
            for sa, sb in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                s = [0, 0, 0]
                s[axe], s[a], s[b] = sens, sa, sb
                coins.append(len(sommets))
                sommets.append((axe, tuple(s)))
            faces += [(coins[0], coins[1], coins[2]), (coins[0], coins[2], coins[3])]
    par_coin = {}
    for rang, (axe, s) in enumerate(sommets):
        par_coin.setdefault(s, {})[axe] = rang
    for trois in par_coin.values():
        faces.append((trois[0], trois[1], trois[2]))
    for axe in range(3):
        a, b = (axe + 1) % 3, (axe + 2) % 3
        for sa in (-1, 1):
            for sb in (-1, 1):
                bouts = []
                for le_long in (-1, 1):
                    s = [0, 0, 0]
                    s[axe], s[a], s[b] = le_long, sa, sb
                    bouts.append(par_coin[tuple(s)])
                quad = (bouts[0][a], bouts[1][a], bouts[1][b], bouts[0][b])
                faces += [(quad[0], quad[1], quad[2]), (quad[0], quad[2], quad[3])]
    # Chaque triangle regarde vers l'extérieur (glTF : sens inverse des aiguilles d'une montre).
    place = np.array([[s[a] * (1.0 if a == axe else 0.8) for a in range(3)] for axe, s in sommets])
    droits = []
    for t in faces:
        m = place[list(t)]
        droits.append(t if np.dot(np.cross(m[1] - m[0], m[2] - m[0]), m.mean(0)) > 0 else (t[0], t[2], t[1]))
    return sommets, np.array(droits)


SOMMETS, FACES = _gabarit()
AXES = np.array([a for a, _ in SOMMETS])
SIGNES = np.array([s for _, s in SOMMETS], float)


def pierre(tas, centre, taille, base=None, use=1.0, teinte=None, casse=0.05):
    """Une pierre taillée à la main : [taille] en mètres, [base] ses trois axes en colonnes."""
    base = np.eye(3) if base is None else base
    demi = np.asarray(taille, float) / 2.0
    ebreche = np.minimum(casse * R.uniform(0.6, 1.5), demi * 0.45)
    p = SIGNES * demi
    for axe in range(3):
        autres = AXES != axe
        p[autres, axe] -= SIGNES[autres, axe] * ebreche[axe]
    # Chaque coin a bougé, et chaque face est un peu bosselée.
    coins = {tuple(s): R.normal(0, 0.012 * use, 3) for s in np.unique(SIGNES, axis=0)}
    p += np.array([coins[tuple(s)] for s in SIGNES]) + R.normal(0, 0.005 * use, p.shape)
    n = np.zeros_like(p)
    n[np.arange(24), AXES] = SIGNES[np.arange(24), AXES]
    n += R.normal(0, 0.09 * use, n.shape)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    decale = R.uniform(0, 7, 2)
    u = np.array([[p[k][(a + 1) % 3], p[k][(a + 2) % 3]] for k, a in enumerate(AXES)]) * 0.55 + decale
    monde = p @ base.T + np.asarray(centre, float)
    gris = R.uniform(0.62, 1.0) if teinte is None else teinte
    chaud = R.uniform(-0.025, 0.025)
    c = np.tile([gris * (1.0 + chaud), gris, gris * (0.95 - chaud), 1.0], (24, 1))
    c[:, :3] *= 0.72 + 0.28 * (p[:, 1:2] / max(demi[1], 1e-3) * 0.5 + 0.5)  # le joint du bas est dans l'ombre
    # Au ras de l'eau, la pierre est mouillée et verte.
    mousse = np.clip((0.35 - monde[:, 1:2]) / 1.6, 0.0, 1.0) * R.uniform(0.5, 1.0) * MOUILLE
    c[:, :3] = c[:, :3] * (1 - mousse) + c[:, :3] * np.array([0.52, 0.6, 0.38]) * mousse
    tas.ajouter(monde, n @ base.T, u, c, FACES)


def tourne_z(angle):
    c, s = math.cos(angle), math.sin(angle)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1.0]])


def tourne_y(angle):
    c, s = math.cos(angle), math.sin(angle)
    return np.array([[c, 0, s], [0, 1.0, 0], [-s, 0, c]])


def nappe(tas, grille, normales, uv, teintes):
    """Une surface en quadrillage : [grille] de forme (lignes, colonnes, 3)."""
    lignes, k = grille.shape[:2]
    p, n = grille.reshape(-1, 3), normales.reshape(-1, 3)
    i = []
    for a in range(lignes - 1):
        for b in range(k - 1):
            q = (a * k + b, a * k + b + 1, (a + 1) * k + b + 1, (a + 1) * k + b)
            for t in ((q[0], q[1], q[2]), (q[0], q[2], q[3])):
                sens = np.dot(np.cross(p[t[1]] - p[t[0]], p[t[2]] - p[t[0]]), n[t[0]] + n[t[1]] + n[t[2]])
                i.append(t if sens > 0 else (t[0], t[2], t[1]))
    c = np.ones((lignes * k, 4))
    c[:, :3] = teintes.reshape(-1, 1) * np.array([1.0, 0.98, 0.94])
    tas.ajouter(p, n, uv.reshape(-1, 2), c, i)

# --- Une forme tournée ---------------------------------------------------------------
def tour(tas, profil, cotes=20, teinte=0.5, dedans=False):
    """Une forme tournée autour de Y : [profil] = [(rayon, hauteur)…], de bas en haut."""
    angles = np.linspace(0, math.tau, cotes + 1)
    g = np.array([[(r * math.cos(a), y, r * math.sin(a)) for a in angles] for r, y in profil])
    n = np.zeros_like(g)
    for k in range(len(profil)):
        a, b = profil[max(k - 1, 0)], profil[min(k + 1, len(profil) - 1)]
        d = np.array([b[1] - a[1], -(b[0] - a[0])]) * (-1 if dedans else 1)
        d = d / max(np.linalg.norm(d), 1e-6)
        n[k] = [(d[0] * math.cos(angle), d[1], d[0] * math.sin(angle)) for angle in angles]
    u = np.array([[(j / cotes * 2, y * 2) for j in range(cotes + 1)] for _, y in profil])
    nappe(tas, g, n, u, np.full(g.shape[:2], teinte))

# --- Le fichier .glb ----------------------------------------------------------------
def enveloppe(points):
    p = np.array(points, float)
    milieu, faces = p.mean(0), []
    for t in ConvexHull(p).simplices:
        a, b, c = p[t]
        faces.append(t if np.dot(np.cross(b - a, c - a), a - milieu) > 0 else t[::-1])
    return p, np.array(faces)


def ecrire(chemin, morceaux, coques=()):
    """[coques] : une liste de points par collision, ou un dictionnaire {nom: points}."""
    donnees, vues, acces, maillages, noeuds, matieres = bytearray(), [], [], [], [], []

    def ranger(tableau, genre, sorte, cible):
        while len(donnees) % 4:
            donnees.append(0)
        vues.append({"buffer": 0, "byteOffset": len(donnees), "byteLength": tableau.nbytes, "target": cible})
        donnees.extend(tableau.tobytes())
        fiche = {"bufferView": len(vues) - 1, "componentType": genre, "count": len(tableau), "type": sorte}
        if sorte == "VEC3":
            fiche["min"], fiche["max"] = tableau.min(0).tolist(), tableau.max(0).tolist()
        if genre == 5121:
            fiche["normalized"] = True
        acces.append(fiche)
        return len(acces) - 1

    for nom, (matiere, tas) in morceaux.items():
        p, n, u, c, i = [np.concatenate(x) for x in (tas.p, tas.n, tas.u, tas.c, tas.i)]
        n = n / np.linalg.norm(n, axis=1, keepdims=True)
        matieres.append({"name": matiere, "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 0.95}})
        maillages.append({"name": nom, "primitives": [{"material": len(matieres) - 1, "attributes": {
            "POSITION": ranger(p.astype("<f4"), 5126, "VEC3", 34962), "NORMAL": ranger(n.astype("<f4"), 5126, "VEC3", 34962),
            "TEXCOORD_0": ranger(u.astype("<f4"), 5126, "VEC2", 34962),
            "COLOR_0": ranger((np.clip(c, 0, 1) * 255).round().astype("u1"), 5121, "VEC4", 34962)},
            "indices": ranger(i.astype("<u4").reshape(-1), 5125, "SCALAR", 34963)}]})
        noeuds.append({"name": nom, "mesh": len(maillages) - 1})
        print("%-10s %6d triangles" % (nom, len(i)))
    nommees = coques if isinstance(coques, dict) else {"Choc%d" % rang: points for rang, points in enumerate(coques)}
    for nom, points in nommees.items():
        p, i = enveloppe(points)
        maillages.append({"name": nom, "primitives": [{"attributes": {"POSITION": ranger(p.astype("<f4"), 5126, "VEC3", 34962)},
                                                                    "indices": ranger(i.astype("<u4").reshape(-1), 5125, "SCALAR", 34963)}]})
        noeuds.append({"name": nom + "-convcolonly", "mesh": len(maillages) - 1})
    while len(donnees) % 4:
        donnees.append(0)
    fiche = json.dumps({"asset": {"version": "2.0", "generator": "mon-jeu"}, "scene": 0,
                        "scenes": [{"nodes": list(range(len(noeuds)))}], "nodes": noeuds, "meshes": maillages, "materials": matieres,
                        "accessors": acces, "bufferViews": vues, "buffers": [{"byteLength": len(donnees)}]}, separators=(",", ":")).encode()
    fiche += b" " * (-len(fiche) % 4)
    with open(chemin, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(fiche) + len(donnees)))
        f.write(struct.pack("<I4s", len(fiche), b"JSON") + fiche)
        f.write(struct.pack("<I4s", len(donnees), b"BIN\0") + donnees)
    print(os.path.basename(chemin), os.path.getsize(chemin) // 1024, "ko")
