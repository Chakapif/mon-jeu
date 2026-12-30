#!/usr/bin/env python3
"""coque.py — La coque de l'église noire, tirée du modèle d'origine (licence : assets/lieux/eglise_noire/License.txt).

    python3 outils/eglise_noire/coque.py <modele_d_origine.glb> assets/lieux/eglise_noire

Écrit eglise.glb (ce qu'on voit) et eglise_choc.glb (le bas des murs, pour les collisions). Ce qui est fait :
- tournée de -17 degrés, puis mise dans le repère du lieu : la façade de l'allée vers +z, le chœur vers +x ;
- croix des trois flèches coupées, pointes des trois porches raccourcies ;
- socle retiré, avec les tombes, sauf ce qui est sous les murs ;
- porte du porche de l'allée percée ;
- posée sur son seuil : le plancher de la porte est à y = 0.
Seulement numpy : aucun logiciel 3D à installer.
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np

TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
TAILLES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

# Croix et pointes : (x, z) dans le repère du jeu, rayon, hauteur où l'on coupe (m, au-dessus du pied du modèle).
COUPES = [
    (-1.3, 1.2, 2.0, 24.55),   # grande flèche
    (6.0, 1.2, 1.6, 18.45),    # deuxième flèche
    (10.4, 1.2, 1.6, 14.2),    # troisième flèche, sur le chœur
    (-1.85, -7.3, 0.8, 4.87),  # petit porche du nord
    (-1.58, 9.97, 0.8, 4.73),  # porche de l'allée
    (-11.0, 1.3, 0.8, 4.75),   # porche de l'ouest
]
SEUIL_M = 1.1                  # le pied de la porte, au-dessus du pied du modèle
SOCLE_M = 1.3                  # sous cette hauteur, ce qui sort du contour des murs est retiré
TOMBES_M = 3.0                 # sous cette hauteur, ce qui est tout entier hors du contour est retiré
MURS_M = (2.7, 6.0)            # hauteurs qui dessinent le contour des murs (les tombes montent à 2,5 m)
CASE_M = 0.5
# La porte du porche de l'allée : x, z, demi-largeur, demi-profondeur, haut (au-dessus du pied du modèle).
PORTE = (-1.7, 9.55, 0.65, 0.45, 3.25)
CHOC_HAUT_M = 4.5              # le choc ne garde que le bas des murs


def lire(chemin):
    d = Path(chemin).read_bytes()
    long_json = struct.unpack("<I", d[12:16])[0]
    j = json.loads(d[20:20 + long_json])
    o = 20 + long_json
    long_bin = struct.unpack("<I", d[o:o + 4])[0]
    return j, d[o + 8:o + 8 + long_bin]


def accesseur(j, b, i):
    a = j["accessors"][i]
    v = j["bufferViews"][a["bufferView"]]
    n = TAILLES[a["type"]]
    t = TYPES[a["componentType"]]
    debut = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    tab = np.frombuffer(b, dtype=t, count=a["count"] * n, offset=debut).astype(np.float64 if t == np.float32 else np.int64)
    return tab.reshape(a["count"], n) if n > 1 else tab


def vers_le_jeu(v):
    """glTF (x, y haut, z) -> plan du modèle (x, y, z haut) -> tourné de -17° -> jeu (X = y', Y = haut, Z = x')."""
    x, y, z = v[:, 0], -v[:, 2], v[:, 1]
    xp = 0.956 * x + 0.292 * y
    yp = -0.292 * x + 0.956 * y
    return np.stack([yp, z, xp], axis=1)


def contour_des_murs(pos):
    """Les cases du plan sous les murs ou dedans : celles qu'on n'atteint pas depuis le bord sans traverser un mur."""
    bas = pos[(pos[:, 1] >= MURS_M[0]) & (pos[:, 1] <= MURS_M[1])]
    x0, z0 = pos[:, 0].min() - 1.0, pos[:, 2].min() - 1.0
    nx = int((pos[:, 0].max() + 1.0 - x0) / CASE_M) + 1
    nz = int((pos[:, 2].max() + 1.0 - z0) / CASE_M) + 1
    mur = np.zeros((nx, nz), bool)
    mur[((bas[:, 0] - x0) / CASE_M).astype(int), ((bas[:, 2] - z0) / CASE_M).astype(int)] = True
    epais = mur.copy()  # une case de plus tout autour : pas de fuite entre deux sommets
    epais[1:, :] |= mur[:-1, :]
    epais[:-1, :] |= mur[1:, :]
    epais[:, 1:] |= mur[:, :-1]
    epais[:, :-1] |= mur[:, 1:]
    dehors = np.zeros_like(mur)
    pile = [(0, 0)]
    while pile:
        i, k = pile.pop()
        if i < 0 or k < 0 or i >= nx or k >= nz or dehors[i, k] or epais[i, k]:
            continue
        dehors[i, k] = True
        pile += [(i + 1, k), (i - 1, k), (i, k + 1), (i, k - 1)]

    def dedans(points):
        i = np.clip(((points[:, 0] - x0) / CASE_M).astype(int), 0, nx - 1)
        k = np.clip(((points[:, 2] - z0) / CASE_M).astype(int), 0, nz - 1)
        return ~dehors[i, k]
    return dedans


def tailler(pos, tri):
    garde = np.ones(len(tri), bool)
    for x, z, rayon, haut in COUPES:
        pres = np.hypot(pos[:, 0] - x, pos[:, 2] - z) <= rayon
        dessus = pres & (pos[:, 1] > haut)
        garde &= ~dessus[tri].all(axis=1)
        pos[dessus, 1] = haut  # ce qui chevauche la coupe s'y arrête : pas de trou
    milieu = pos[tri].mean(axis=1)
    dedans = contour_des_murs(pos)
    hors = np.stack([~dedans(pos[tri[:, i]]) for i in range(3)], axis=1)
    haut_du_tri = pos[tri][:, :, 1].max(axis=1)
    # Le socle : bas et dépassant du contour, même d'un coin (ses grands triangles ont leur milieu dedans).
    garde &= ~((haut_du_tri < SOCLE_M) & hors.any(axis=1))
    # Les tombes : tout entières dehors, et basses.
    garde &= ~((haut_du_tri < TOMBES_M) & hors.all(axis=1))
    px, pz, demi_l, demi_p, haut = PORTE
    garde &= ~((np.abs(milieu[:, 0] - px) < demi_l) & (np.abs(milieu[:, 2] - pz) < demi_p)
               & (milieu[:, 1] > SEUIL_M - 0.05) & (milieu[:, 1] < haut))
    return tri[garde]


def compacter(tri, *colonnes):
    utiles, nouveaux = np.unique(tri, return_inverse=True)
    return nouveaux.reshape(-1, 3), [c[utiles] for c in colonnes]


class Tampon:
    def __init__(self):
        self.morceaux, self.vues, self.accesseurs, self.taille = [], [], [], 0

    def vue(self, octets, cible=None):
        while self.taille % 4:
            self.morceaux.append(b"\0")
            self.taille += 1
        v = {"buffer": 0, "byteOffset": self.taille, "byteLength": len(octets)}
        if cible:
            v["target"] = cible
        self.morceaux.append(octets)
        self.taille += len(octets)
        self.vues.append(v)
        return len(self.vues) - 1

    def accesseur(self, tab, type_, sommets=False):
        donnees = tab.astype(np.uint32 if type_ == "SCALAR" else np.float32)
        a = {"bufferView": self.vue(donnees.tobytes(), 34963 if type_ == "SCALAR" else 34962),
             "componentType": 5125 if type_ == "SCALAR" else 5126, "count": len(tab), "type": type_}
        if sommets:
            a["min"] = [float(v) for v in donnees.min(axis=0)]
            a["max"] = [float(v) for v in donnees.max(axis=0)]
        self.accesseurs.append(a)
        return len(self.accesseurs) - 1


def ecrire(chemin, j):
    binaire = b"".join(j.pop("_morceaux"))
    binaire += b"\0" * (-len(binaire) % 4)
    j["buffers"][0]["byteLength"] = len(binaire)
    texte = json.dumps(j, separators=(",", ":")).encode()
    texte += b" " * (-len(texte) % 4)
    total = 12 + 8 + len(texte) + 8 + len(binaire)
    Path(chemin).write_bytes(struct.pack("<III", 0x46546C67, 2, total) + struct.pack("<II", len(texte), 0x4E4F534A) + texte
                             + struct.pack("<II", len(binaire), 0x004E4942) + binaire)


def scene(nom, tampon, primitive, extra):
    j = {"asset": {"version": "2.0", "generator": "outils/eglise_noire/coque.py"}, "scene": 0,
         "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": nom}],
         "meshes": [{"name": nom, "primitives": [primitive]}], "accessors": tampon.accesseurs,
         "bufferViews": tampon.vues, "buffers": [{"byteLength": 0}], "_morceaux": tampon.morceaux}
    j.update(extra)
    return j


def main(source, dossier):
    j, b = lire(source)
    p = j["meshes"][0]["primitives"][0]
    pos = vers_le_jeu(accesseur(j, b, p["attributes"]["POSITION"]))
    normales = vers_le_jeu(accesseur(j, b, p["attributes"]["NORMAL"]))
    uv = accesseur(j, b, p["attributes"]["TEXCOORD_0"])
    tri = accesseur(j, b, p["indices"]).reshape(-1, 3)
    avant = len(tri)
    tri = tailler(pos, tri)
    pos[:, 1] -= SEUIL_M
    dossier = Path(dossier)
    dossier.mkdir(parents=True, exist_ok=True)

    t, (pos_v, nor_v, uv_v) = compacter(tri, pos, normales, uv)
    tampon = Tampon()
    attributs = {"POSITION": tampon.accesseur(pos_v, "VEC3", True), "NORMAL": tampon.accesseur(nor_v, "VEC3"),
                 "TEXCOORD_0": tampon.accesseur(uv_v, "VEC2")}
    indices = tampon.accesseur(t.reshape(-1), "SCALAR")
    images = []
    for image in j["images"]:
        v = j["bufferViews"][image["bufferView"]]
        octets = b[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        images.append({"bufferView": tampon.vue(octets), "mimeType": image["mimeType"],
                       "name": image["name"].replace("stavkirke_sombre", "eglise")})
    materiau = dict(j["materials"][0], name="eglise")
    ecrire(dossier / "eglise.glb", scene("Eglise", tampon, {"attributes": attributs, "indices": indices, "material": 0},
                                         {"materials": [materiau], "textures": j["textures"], "samplers": j["samplers"],
                                          "images": images}))

    bas = tri[pos[tri][:, :, 1].min(axis=1) < CHOC_HAUT_M - SEUIL_M]
    tc, (pos_c,) = compacter(bas, pos)
    tampon = Tampon()
    ecrire(dossier / "eglise_choc.glb", scene("EgliseChoc", tampon,
                                              {"attributes": {"POSITION": tampon.accesseur(pos_c, "VEC3", True)},
                                               "indices": tampon.accesseur(tc.reshape(-1), "SCALAR")}, {}))
    print("coque : %d triangles sur %d ; choc : %d ; de %.1f à %.1f m de haut ; x %.1f..%.1f ; z %.1f..%.1f"
          % (len(t), avant, len(tc), pos_v[:, 1].min(), pos_v[:, 1].max(), pos_v[:, 0].min(), pos_v[:, 0].max(),
             pos_v[:, 2].min(), pos_v[:, 2].max()))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
