#!/usr/bin/env python3
"""L'arbre-monde : un arbre mort de 75 m, vu de partout. Écrit un .glb sans matière.

    python3 outils/mondes/grand_arbre.py assets/mondes_modeles/arbre_monde.glb

Un tronc tordu, des racines qui s'agrippent, des branches qui se divisent quatre fois.
Aucun modèle libre de cette taille n'était assez sombre ni assez détaillé de près.
"""
import json
import struct
import sys

import numpy as np

R = np.random.default_rng(12)
points, normales, uvs, triangles = [], [], [], []


def tube(axe, rayons, cotes):
    """Une branche : des anneaux autour d'une ligne, sans torsion brusque, l'écorce dans le sens du bois."""
    axe = np.array(axe)
    avant = np.gradient(axe, axis=0)
    avant /= np.linalg.norm(avant, axis=1, keepdims=True)
    cote = np.cross(avant[0], [0.3, 0.1, 1.0])
    debut = sum(map(len, points))
    tours = max(1, round(2 * np.pi * rayons[0] / 3.0))
    long = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(axe, axis=0), axis=1))]) / 3.0
    a = np.linspace(0, 2 * np.pi, cotes + 1)
    phase = R.uniform(0, 6.28)
    for i, (p, d, r) in enumerate(zip(axe, avant, rayons)):
        cote = cote - d * (cote @ d)
        cote /= np.linalg.norm(cote)
        autre = np.cross(d, cote)
        # Des cannelures : le bois mort n'est jamais rond.
        relief = 1 + 0.13 * np.sin(5 * a + phase + i * 0.25) + 0.07 * np.sin(9 * a - phase + i * 0.4)
        n = np.cos(a)[:, None] * cote + np.sin(a)[:, None] * autre
        points.append(p + n * (r * relief)[:, None])
        normales.append(n)
        uvs.append(np.column_stack([a / (2 * np.pi) * tours, np.full(cotes + 1, long[i])]))
    for i in range(len(axe) - 1):
        for j in range(cotes):
            k = debut + i * (cotes + 1) + j
            triangles.extend([(k, k + cotes + 1, k + 1), (k + 1, k + cotes + 1, k + cotes + 2)])


def branche(depart, sens, longueur, rayon, niveau):
    n = max(4, int(longueur / (2.2 if niveau else 3.0)))
    axe, p, d = [np.array(depart, float)], np.array(depart, float), np.array(sens, float)
    courbure = R.normal(size=3) * (0.1 if niveau else 0.03)
    for i in range(n):
        d = d + courbure + R.normal(size=3) * (0.16 if niveau else 0.05)
        d[1] += (0.13, 0.05, 0.05, -0.05, -0.05)[niveau]  # les grosses se redressent, le bout retombe
        d /= np.linalg.norm(d)
        p = p + d * longueur / n
        axe.append(p)
        if R.random() < 0.3:
            courbure = R.normal(size=3) * (0.12 if niveau else 0.06)
    t = np.linspace(0, 1, n + 1)
    rayons = rayon * (1 - 0.78 * t ** 1.1)
    if niveau == 0:
        rayons = rayon * (0.36 + 0.64 * (1 - t) ** 0.9 + 0.75 * np.exp(-t * 16))
    tube(axe, rayons, (16, 9, 6, 4, 3)[niveau])
    if niveau == 4:
        return
    nombre = (11, 7, 5, 3)[niveau]
    for k in range(nombre):
        u = (0.38 if niveau == 0 else 0.25) + (0.62 if niveau == 0 else 0.72) * (k + R.uniform(0.2, 0.8)) / nombre
        i = min(int(u * n), n - 1)
        ici = axe[i] + (axe[i + 1] - axe[i]) * (u * n - i)
        le_long = axe[i + 1] - axe[i]
        le_long /= np.linalg.norm(le_long)
        angle = k * 2.4 + R.uniform(-0.5, 0.5)
        dehors = np.array([np.cos(angle), R.uniform(-0.1, 0.35), np.sin(angle)]) if niveau == 0 else R.normal(size=3)
        dehors -= le_long * (dehors @ le_long)
        dehors /= np.linalg.norm(dehors)
        ouvert = R.uniform(0.75, 1.2)
        suite = longueur * R.uniform(0.42, 0.62) * (1.15 - 0.55 * u)
        branche(ici, le_long * np.cos(ouvert) + dehors * np.sin(ouvert), suite, np.interp(u, t, rayons) * R.uniform(0.5, 0.68), niveau + 1)


branche([0, -3, 0], [0.04, 1, 0.03], 68, 4.8, 0)
for k in range(9):  # les racines plongent dans l'éperon
    a = k * 2 * np.pi / 9 + R.uniform(-0.2, 0.2)
    long, h = R.uniform(11, 19), R.uniform(3.5, 6.5)
    s = np.linspace(0, 1, 9)
    a = a + np.cumsum(R.normal(size=9)) * 0.06
    r = 2.6 + s * long
    tube(np.column_stack([np.cos(a) * r, h * (1 - s) ** 2.2 - 2.6 * s ** 1.5 + 0.5 * np.sin(s * 9 + k), np.sin(a) * r]), 1.9 * (1 - s) ** 0.8 + 0.25, 8)

p, n, uv = (np.concatenate(x).astype("<f4") for x in (points, normales, uvs))
t = np.array(triangles, "<u4")
# Les triangles doivent regarder dehors.
f = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
a_l_envers = np.einsum("ij,ij->i", f, n[t[:, 0]]) < 0
t[a_l_envers] = t[a_l_envers][:, ::-1]
blocs = [p.tobytes(), n.tobytes(), uv.tobytes(), t.tobytes()]
debuts = np.concatenate([[0], np.cumsum([len(b) for b in blocs])]).tolist()
scene = {
    "asset": {"version": "2.0", "generator": "outils/mondes/grand_arbre.py"}, "scene": 0, "scenes": [{"nodes": [0]}],
    "nodes": [{"name": "ArbreMonde", "mesh": 0}],
    "meshes": [{"name": "ArbreMonde", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3}]}],
    "buffers": [{"byteLength": debuts[-1]}],
    "bufferViews": [{"buffer": 0, "byteOffset": debuts[i], "byteLength": len(b), "target": 34963 if i == 3 else 34962} for i, b in enumerate(blocs)],
    "accessors": [
        {"bufferView": 0, "componentType": 5126, "count": len(p), "type": "VEC3", "min": p.min(0).tolist(), "max": p.max(0).tolist()},
        {"bufferView": 1, "componentType": 5126, "count": len(p), "type": "VEC3"},
        {"bufferView": 2, "componentType": 5126, "count": len(p), "type": "VEC2"},
        {"bufferView": 3, "componentType": 5125, "count": t.size, "type": "SCALAR"}],
}
entete = json.dumps(scene).encode()
entete += b" " * (-len(entete) % 4)
donnees = b"".join(blocs)
with open(sys.argv[1], "wb") as sortie:
    sortie.write(struct.pack("<4sII", b"glTF", 2, 28 + len(entete) + len(donnees)))
    sortie.write(struct.pack("<I4s", len(entete), b"JSON") + entete + struct.pack("<I4s", len(donnees), b"BIN\0") + donnees)
print("%d points, %d triangles, de %.0f à %.0f m, large de %.0f m, %d Ko" % (
    len(p), len(t), p[:, 1].min(), p[:, 1].max(), np.ptp(p[:, 0]), (len(donnees)) // 1024))
# Une silhouette, pour juger sans ouvrir le jeu.
if len(sys.argv) > 2:
    from PIL import Image, ImageDraw
    image = Image.new("RGB", (900, 900), (188, 194, 202))
    d = ImageDraw.Draw(image)
    e = 880 / 95
    for tri in p[t][np.argsort(-p[t][:, 0, 2])]:
        v = int(40 + 50 * abs(np.dot(np.cross(tri[1] - tri[0], tri[2] - tri[0]) / (np.linalg.norm(np.cross(tri[1] - tri[0], tri[2] - tri[0])) + 1e-9), [-0.5, 0.6, -0.6])))
        d.polygon([(450 + x * e, 850 - y * e) for x, y, _ in tri], fill=(v, v - 2, v - 4))
    image.save(sys.argv[2])
