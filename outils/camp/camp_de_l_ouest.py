#!/usr/bin/env python3
"""camp_de_l_ouest.py : la tente, la bannière et le foyer du camp de l'ouest (points_tenus.gd).

    python3 outils/camp/camp_de_l_ouest.py  # écrit assets/objets/camp_*.glb

Sans Blender. Les images sont celles de assets/objets/matieres (Poly Haven, CC0) : aucune de plus en
mémoire. Une version « _loin » pour la tente et la bannière, montrée au-delà de 35 m.
"""
import json
import math
import os
import struct
import numpy as np

SORTIE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "objets")
hasard = np.random.default_rng(7)


class Maille:
    """Des triangles rangés par matière."""

    def __init__(self):
        self.lots = {}

    def ajouter(self, matiere, points, uv, faces):
        lot = self.lots.setdefault(matiere, [[], [], [], 0])
        lot[0].append(np.asarray(points, float))
        lot[1].append(np.asarray(uv, float))
        lot[2].append(np.asarray(faces, int) + lot[3])
        lot[3] += len(points)

    def nappe(self, matiere, grille, uv):
        """grille : (n, m, 3), une surface souple."""
        n, m = grille.shape[:2]
        k = np.arange(n * m).reshape(n, m)
        a, b, c, d = k[:-1, :-1].ravel(), k[1:, :-1].ravel(), k[1:, 1:].ravel(), k[:-1, 1:].ravel()
        self.ajouter(matiere, grille.reshape(-1, 3), uv.reshape(-1, 2), np.r_[np.c_[a, b, c], np.c_[a, c, d]])

    def baton(self, matiere, points, rayon, cotes=7, bout=None, pas=1.2):
        """Un tube qui suit des points, bouché aux deux bouts."""
        points = np.asarray(points, float)
        rayons = np.linspace(rayon, bout if bout else rayon, len(points))
        axe = points[-1] - points[0]
        axe /= np.linalg.norm(axe)
        u = np.cross(axe, [0, 0, 1] if abs(axe[2]) < 0.9 else [1, 0, 0])
        u /= np.linalg.norm(u)
        v = np.cross(axe, u)
        t = np.linspace(0, 2 * math.pi, cotes + 1)
        long = np.r_[0, np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))]
        g = np.array([p + r * (np.cos(t)[:, None] * u + np.sin(t)[:, None] * v) for p, r in zip(points, rayons)])
        uv = np.array([np.c_[t / (2 * math.pi) * max(rayon * 7, 0.2), np.full(cotes + 1, l * pas)] for l in long])
        # Le tour va de u vers v, et u x v = axe : lu dans cet ordre, le tube regarde dehors.
        self.nappe(matiere, g.transpose(1, 0, 2), uv.transpose(1, 0, 2))
        rond = np.vstack([[0.5, 0.5], 0.5 + 0.08 * np.c_[np.cos(t), np.sin(t)]])
        self.ajouter(matiere, np.vstack([points[0], g[0]]), rond, [[0, i + 2, i + 1] for i in range(cotes)])
        self.ajouter(matiere, np.vstack([points[-1], g[-1]]), rond, [[0, i + 1, i + 2] for i in range(cotes)])


def normales(points, faces):
    # Les bords doublés par les coutures partagent leur normale.
    cles, retour = np.unique(np.round(points, 4), axis=0, return_inverse=True)
    retour = retour.ravel()
    n = np.zeros((len(cles), 3))
    f = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
    for i in range(3):
        np.add.at(n, retour[faces[:, i]], f)
    n = n[retour]
    return n / np.linalg.norm(n, axis=1, keepdims=True).clip(1e-9)


# image, teinte, vue des deux côtés
MATIERES = {
    "toile": ("toile_sale", [0.80, 0.76, 0.70], True),
    "drap": ("laine_brune", [1.0, 0.16, 0.12], True),
    "bois": ("bois_brut", [0.62, 0.55, 0.48], False),
    "ecorce": ("ecorce", [0.55, 0.50, 0.46], False),
    "pierre": ("pierre_grise", [0.75, 0.72, 0.70], False),
}


def ecrire(nom, mailles):
    """mailles : {nom du nœud: Maille}"""
    binaire = bytearray()
    j = {"asset": {"version": "2.0", "generator": "outils/camp/camp_de_l_ouest.py"}, "scene": 0, "scenes": [{"nodes": []}],
         "nodes": [], "meshes": [], "materials": [], "textures": [], "images": [],
         "samplers": [{"wrapS": 10497, "wrapT": 10497}], "accessors": [], "bufferViews": []}

    def donnee(a, sorte, genre, cible, bornes=False):
        while len(binaire) % 4:
            binaire.append(0)
        j["bufferViews"].append({"buffer": 0, "byteOffset": len(binaire), "byteLength": a.nbytes, "target": cible})
        binaire.extend(a.tobytes())
        fiche = {"bufferView": len(j["bufferViews"]) - 1, "componentType": genre, "count": len(a), "type": sorte}
        if bornes:
            fiche.update(min=a.min(0).tolist(), max=a.max(0).tolist())
        j["accessors"].append(fiche)
        return len(j["accessors"]) - 1

    def image(fichier):
        j["images"].append({"uri": "matieres/%s.jpg" % fichier})
        j["textures"].append({"source": len(j["images"]) - 1, "sampler": 0})
        return {"index": len(j["textures"]) - 1}

    connues = {}
    for noeud, maille in mailles.items():
        surfaces = []
        for matiere, (p, uv, f, _) in maille.lots.items():
            if matiere not in connues:
                fichier, teinte, deux = MATIERES[matiere]
                j["materials"].append({"name": matiere, "doubleSided": deux, "normalTexture": image(fichier + "_n"),
                    "pbrMetallicRoughness": {"baseColorTexture": image(fichier + "_c"), "baseColorFactor": teinte + [1.0],
                                             "metallicFactor": 0.0, "roughnessFactor": 0.95}})
                connues[matiere] = len(j["materials"]) - 1
            p, uv, f = np.vstack(p), np.vstack(uv), np.vstack(f)
            surfaces.append({"material": connues[matiere], "indices": donnee(f.astype("<u2").ravel(), "SCALAR", 5123, 34963),
                "attributes": {"POSITION": donnee(p.astype("<f4"), "VEC3", 5126, 34962, True),
                               "NORMAL": donnee(normales(p, f).astype("<f4"), "VEC3", 5126, 34962),
                               "TEXCOORD_0": donnee(uv.astype("<f4"), "VEC2", 5126, 34962)}})
        j["meshes"].append({"name": noeud, "primitives": surfaces})
        j["nodes"].append({"name": noeud, "mesh": len(j["meshes"]) - 1})
        j["scenes"][0]["nodes"].append(len(j["nodes"]) - 1)
        print(nom, noeud, sum(len(np.vstack(l[2])) for l in maille.lots.values()), "triangles,", len(maille.lots), "matière(s)")
    while len(binaire) % 4:
        binaire.append(0)
    j["buffers"] = [{"byteLength": len(binaire)}]
    texte = json.dumps(j, separators=(",", ":")).encode()
    texte += b" " * (-len(texte) % 4)
    with open(os.path.join(SORTIE, nom + ".glb"), "wb") as sortie:
        sortie.write(struct.pack("<4sII", b"glTF", 2, 28 + len(texte) + len(binaire)))
        sortie.write(struct.pack("<I4s", len(texte), b"JSON") + texte)
        sortie.write(struct.pack("<I4s", len(binaire), b"BIN\0") + bytes(binaire))


LARGE, LONG, HAUT = 3.9, 4.8, 2.75  # m ; le héros mesure 2,16 m


def toit(maille, travers, longueur):
    """La toile, tendue du sol au sol par-dessus la faîtière. Elle pend entre les piquets et fait des plis."""
    v, u = np.meshgrid(np.linspace(-1, 1, travers), np.linspace(0, 1, longueur))
    z = (u - 0.5) * LONG
    faite = HAUT - 0.16 * np.sin(math.pi * u)
    a = np.abs(v)
    x = v * LARGE / 2
    y = faite * (1 - a)
    creux = 0.20 * np.sin(math.pi * a) * (0.55 + 0.45 * np.sin(math.pi * u) ** 2)
    plis = 0.035 * np.sin(u * 23 + 1.3 * np.sin(v * 4)) * a + 0.02 * np.sin(u * 41 + v * 6) * a ** 2
    pente = math.hypot(HAUT, LARGE / 2)
    nx, ny = HAUT / pente, LARGE / 2 / pente
    x -= np.sign(v) * nx * (creux - plis)
    y -= ny * (creux - plis)
    leve = 0.10 * np.sin(math.pi * u * 4) ** 2 * a ** 6  # entre deux piquets, le bas remonte et rentre
    x -= np.sign(v) * leve * 1.2
    y = np.maximum(y + leve, 0.02)
    z = z * (1 + 0.05 * a)
    maille.nappe("toile", np.dstack([x, y, z]), np.dstack([v * pente * 0.55, u * LONG * 0.55]))


def fond(maille, z, sens, ouvert, pas=9):
    """Un pan de fond : deux triangles de toile. Ouvert : chacun ramené contre son montant."""
    for cote in (-1, 1):
        t, h = np.meshgrid(np.linspace(0, 1, pas), np.linspace(0, 1, pas))  # t : du milieu au bord, h : du sol au faîte
        demi = LARGE / 2 * (1 - h) * 0.97
        debut = 0.62 * (1 - h) ** 0.6 if ouvert else 0.0
        x = cote * demi * (debut + (1 - debut) * t)
        y = h * (HAUT - 0.05) + 0.02
        fronce = (0.11 if ouvert else 0.045) * np.sin(t * (16 if ouvert else 9) + h * 3) * (1 - h)
        gonfle = 0.16 * (1 - t) * (1 - h) if ouvert else 0.06 * np.sin(math.pi * h)
        maille.nappe("toile", np.dstack([x, y, z + sens * (fronce + gonfle)]), np.dstack([x * 0.55, y * 0.55]))


def tente():
    pres = Maille()
    toit(pres, 21, 19)
    fond(pres, -LONG / 2 + 0.06, -1, False)
    fond(pres, LONG / 2 - 0.06, 1, True)
    for z in (-LONG / 2, LONG / 2):
        for cote in (-1, 1):  # les montants se croisent et dépassent
            pres.baton("bois", [[cote * (LARGE / 2 + 0.05), 0, z], [cote * 0.02, HAUT * 0.99, z],
                                [-cote * 0.38, HAUT * 1.19, z]], 0.055, 6, 0.038)
    pres.baton("bois", [[0, HAUT + 0.02, -LONG / 2 - 0.3], [0.03, HAUT - 0.12, 0], [0, HAUT + 0.02, LONG / 2 + 0.3]], 0.05, 6, 0.045)
    for cote in (-1, 1):
        for i in range(5):  # les piquets
            z = (i / 4 - 0.5) * LONG * 1.05
            pres.baton("bois", [[cote * (LARGE / 2 - 0.02), -0.05, z], [cote * (LARGE / 2 + 0.12), 0.26, z]], 0.026, 4, 0.032)
        for z in (-LONG / 2, LONG / 2):  # les cordes
            sens = math.copysign(1.0, z)
            pres.baton("bois", [[0, HAUT, z], [cote * 0.55, HAUT * 0.42, z + sens * 0.75], [cote, 0.0, z + sens * 1.5]], 0.012, 3)
    loin = Maille()
    toit(loin, 7, 5)
    fond(loin, -LONG / 2 + 0.06, -1, False, 3)
    fond(loin, LONG / 2 - 0.06, 1, True, 3)
    ecrire("camp_tente", {"Tente": pres, "Tente_loin": loin})


def drap(maille, large, haut, y0, colonnes, rangs):
    """Un drap long, froncé en haut, effiloché en bas."""
    u, h = np.meshgrid(np.linspace(-1, 1, colonnes), np.linspace(0, 1, rangs))
    usure = 0.10 * np.abs(np.sin(u * 5.2 + 0.6)) + 0.13 * (np.abs(u) < 0.22) + 0.05 * np.sin(u * 17)
    y = y0 - h * haut * (1 - usure * h ** 3)
    x = u * large / 2 * (1 - 0.10 * h + 0.03 * np.sin(h * 9))
    z = 0.10 + (0.03 + 0.10 * h) * np.sin(u * 6.5 + h * 2.2) + 0.10 * np.sin(h * 3.1)
    maille.nappe("drap", np.dstack([x, y, z]), np.dstack([u * large * 0.4, h * haut * 0.8]))


def banniere():
    pres = Maille()
    pres.baton("bois", [[0, -0.2, 0], [0.03, 2.4, 0.01], [0, 4.9, 0]], 0.065, 7, 0.045)
    pres.baton("bois", [[-0.85, 4.45, 0.08], [0, 4.50, 0.08], [0.85, 4.44, 0.08]], 0.036, 6)
    drap(pres, 1.45, 2.7, 4.46, 17, 15)
    for x in (-0.55, 0.0, 0.55):  # les attaches
        pres.baton("bois", [[x, 4.53, 0.05], [x, 4.40, 0.13]], 0.05, 5)
    loin = Maille()
    loin.baton("bois", [[0, -0.2, 0], [0, 4.9, 0]], 0.06, 4)
    drap(loin, 1.45, 2.7, 4.46, 5, 4)
    ecrire("camp_banniere", {"Banniere": pres, "Banniere_loin": loin})


def caillou(maille, centre, taille):
    t, h = np.meshgrid(np.linspace(0, 2 * math.pi, 8), np.linspace(-math.pi / 2, math.pi / 2, 5))
    p = np.dstack([np.cos(h) * np.cos(t), np.sin(h), np.cos(h) * np.sin(t)])
    bosses = 1 + 0.20 * np.sin(p[..., 0] * 3.1 + hasard.uniform(0, 6)) * np.cos(p[..., 2] * 2.7 + hasard.uniform(0, 6))
    p = p * bosses[..., None] * np.array(taille) * 0.5
    a = hasard.uniform(0, 6.3)
    p = np.dstack([p[..., 0] * math.cos(a) - p[..., 2] * math.sin(a), p[..., 1], p[..., 0] * math.sin(a) + p[..., 2] * math.cos(a)])
    maille.nappe("pierre", p + np.array(centre), np.dstack([t * 0.12, h * 0.2]))


def foyer():
    pres = Maille()
    for i in range(11):
        a = i / 11 * 2 * math.pi + hasard.uniform(-0.08, 0.08)
        g = hasard.uniform(0.85, 1.2)
        caillou(pres, [math.cos(a) * 0.78, 0.10, math.sin(a) * 0.78], [0.46 * g, 0.36 * g, 0.38])
    for i in range(6):  # les bûches, appuyées les unes sur les autres
        a = i / 6 * 2 * math.pi + 0.3
        c, s = math.cos(a), math.sin(a)
        pres.baton("ecorce", [[c * 0.62, 0.05, s * 0.62], [c * 0.28, 0.32, s * 0.28], [-c * 0.08, 0.60, -s * 0.08]], 0.085, 7, 0.06, 2.0)
    ecrire("camp_foyer", {"Foyer": pres})


tente()
banniere()
foyer()
