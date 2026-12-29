"""De la roche calculée, pour les mondes du combat final : ce que partagent les scripts de
outils/monde_*/. Il faut numpy et scipy (et Pillow pour vue()).

Une maille est un tuple : nom, sommets, normales, un hasard par sommet (couleur, rouge).
"""
import json
import struct

import numpy as np
from scipy.spatial import cKDTree


def bruit(p, graine, octaves=4):
    """Un bruit doux, entre -1 et 1 environ, somme de sinus tournés : pas d'image à lire."""
    h = np.random.default_rng(graine)
    total, force, poids = np.zeros(len(p)), 1.0, 0.0
    for o in range(octaves):
        for _ in range(5):
            d = h.normal(size=3)
            d /= np.linalg.norm(d)
            total += force * np.sin(p @ d * 2.0 ** o + h.uniform(0, 6.28) + 0.8 * np.sin(p @ h.normal(size=3) * 2.0 ** o * 0.6))
        poids += force * 2.2
        force *= 0.5
    return total / poids


def blocs(p, taille, graine):
    """Bruit cellulaire : pour chaque point, le hasard de son bloc et sa distance à la fente."""
    h = np.random.default_rng(graine)
    etire = p / np.array(taille)
    bas, haut = etire.min(0) - 1.5, etire.max(0) + 1.5
    n = int(np.prod(haut - bas))
    germes = h.uniform(bas, haut, size=(n, 3))
    d, i = cKDTree(germes).query(etire, k=2)
    return h.uniform(0, 1, n)[i[:, 0]], d[:, 1] - d[:, 0]


def facettes(p, tri):
    """Entre la facette et le lisse : une cassure, pas un galet."""
    f = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
    lisse = np.zeros_like(p)
    for k in range(3):
        np.add.at(lisse, tri[:, k], f)
    lisse /= np.linalg.norm(lisse, axis=1, keepdims=True) + 1e-9
    f /= np.linalg.norm(f, axis=1, keepdims=True) + 1e-9
    n = f[:, None, :] * 0.6 + lisse[tri] * 0.4
    n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-9
    return p[tri].reshape(-1, 3), n.reshape(-1, 3)


def enregistrer(chemin, mailles):
    morceaux, vues, acces, formes, noeuds = b"", [], [], [], []

    def ajouter(donnees, genre, bornes=False):
        nonlocal morceaux
        vues.append({"buffer": 0, "byteOffset": len(morceaux), "byteLength": donnees.nbytes})
        a = {"bufferView": len(vues) - 1, "componentType": {"f": 5126, "I": 5125, "B": 5121}[donnees.dtype.char],
             "count": len(donnees), "type": genre}
        if donnees.dtype.char == "B":
            a["normalized"] = True
        if bornes:
            a["min"], a["max"] = donnees.min(0).tolist(), donnees.max(0).tolist()
        acces.append(a)
        morceaux += donnees.tobytes()
        morceaux += b"\0" * (-len(morceaux) % 4)
        return len(acces) - 1

    for nom, p, n, c in mailles:
        uv = np.tile(np.array([[0, -9]], "f4"), (len(p), 1))
        couleur = np.stack([c * 255, c * 0, c * 0, c * 0 + 255], 1).astype("u1")
        formes.append({"name": nom, "primitives": [{"attributes": {
            "POSITION": ajouter(p.astype("f4"), "VEC3", True), "NORMAL": ajouter(n.astype("f4"), "VEC3"),
            "TEXCOORD_0": ajouter(uv, "VEC2"), "COLOR_0": ajouter(couleur, "VEC4")},
            "indices": ajouter(np.arange(len(p), dtype="u4"), "SCALAR")}]})
        noeuds.append({"name": nom, "mesh": len(formes) - 1})
        print(nom, len(p) // 3, "triangles", p.min(0).round(1), p.max(0).round(1))
    texte = json.dumps({"asset": {"version": "2.0", "generator": "outils/monde/roches.py"}, "scene": 0,
                        "scenes": [{"nodes": list(range(len(noeuds)))}], "nodes": noeuds, "meshes": formes,
                        "accessors": acces, "bufferViews": vues, "buffers": [{"byteLength": len(morceaux)}]}).encode()
    texte += b" " * (-len(texte) % 4)
    with open(chemin, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(texte) + len(morceaux)))
        f.write(struct.pack("<II", len(texte), 0x4E4F534A) + texte)
        f.write(struct.pack("<II", len(morceaux), 0x004E4942) + morceaux)


def vue(chemin, mailles):
    """Une image de contrôle, de côté, sans ouvrir le jeu."""
    from PIL import Image
    large, W, H = 4.2, 1700, 420
    image, prof = np.full((H, W), 18.0), np.full((H, W), -1e9)
    s = np.array([-0.6, 0.5, 0.62])
    s /= np.linalg.norm(s)
    x0 = 0
    for nom, p, n, c in mailles:
        dx = p[:, 0].max() - p[:, 0].min()
        q = np.stack([(p[:, 0] - p[:, 0].min()) * large + x0, (56 - p[:, 1]) * large], 1).reshape(-1, 3, 2)
        z, clair = p[:, 2].reshape(-1, 3).mean(1), np.clip((n @ s).reshape(-1, 3).mean(1), 0, 1) * 200 + 25
        for (a, b, d), pz, l in zip(q, z, clair):
            xs, ys = [int(v) for v in (min(a[0], b[0], d[0]), max(a[0], b[0], d[0]) + 1)], [int(v) for v in (min(a[1], b[1], d[1]), max(a[1], b[1], d[1]) + 1)]
            if xs[0] < 0 or xs[1] >= W or ys[0] < 0 or ys[1] >= H:
                continue
            X, Y = np.meshgrid(np.arange(xs[0], xs[1] + 1), np.arange(ys[0], ys[1] + 1))
            D = (b[0] - a[0]) * (d[1] - a[1]) - (d[0] - a[0]) * (b[1] - a[1])
            if abs(D) < 1e-6:
                continue
            u = ((X - a[0]) * (d[1] - a[1]) - (d[0] - a[0]) * (Y - a[1])) / D
            v = ((b[0] - a[0]) * (Y - a[1]) - (X - a[0]) * (b[1] - a[1])) / D
            m = (u >= -0.01) & (v >= -0.01) & (u + v <= 1.01) & (pz > prof[Y, X])
            image[Y[m], X[m]], prof[Y[m], X[m]] = l, pz
        x0 += dx * large + 25
    Image.fromarray(image.astype("u1")).save(chemin, quality=90)
