"""pins.py <arbres de la lande> <sources Poly Haven> <branches nues .npz> <sortie> : les arbres des îles vus de près.

Les arbres de la lande tiennent chaque branche sur un seul panneau : de près, on voit des plaques.
Ici, la même silhouette (mêmes troncs, mêmes branches, lus dans leurs .glb), mais chaque branche est
un morceau de bois qui porte une dizaine de petits rameaux. S'y ajoute un arbre mort, tordu par le vent.
Rien n'est posé ici au hasard d'une partie à l'autre : les tirages sont fixes.
Images : rameaux des modèles pine_tree_01 et fir_tree_01, écorce bark_willow_02 (Poly Haven, CC0).
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter, label

LARGE, HAUT = 2048, 1024
DENSITE = 700  # points de l'image pour un mètre
COTES, ANNEAU = 16, 32  # un étage du tronc de la lande : deux anneaux de 16 points
PINS = {"pin_vieux": ("pin", 40, 7), "pin_fin": ("pin", 38, 7), "sapin_fin": ("sapin", 48, 7)}


# --- Les fichiers .glb --------------------------------------------------------------

def lire(chemin):
    b = Path(chemin).read_bytes()
    n = struct.unpack("<I", b[12:16])[0]
    g, donnees = json.loads(b[20:20 + n]), b[28 + n:]

    def tableau(i):
        a = g["accessors"][i]
        v = g["bufferViews"][a["bufferView"]]
        k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        t = {5126: "<f4", 5125: "<u4", 5123: "<u2"}[a["componentType"]]
        return np.frombuffer(donnees, t, a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k)

    p = g["meshes"][0]["primitives"][0]
    return {k: tableau(i).astype(float) for k, i in p["attributes"].items()}


def ecrire(chemin, surfaces):
    octets, vues, acces, parties = b"", [], [], []

    def ranger(a, cible, genre):
        nonlocal octets
        octets += b"\0" * (-len(octets) % 4)
        vues.append({"buffer": 0, "byteOffset": len(octets), "byteLength": a.nbytes, "target": cible})
        d = {"bufferView": len(vues) - 1, "componentType": 5126 if a.dtype == np.float32 else 5125,
             "count": len(a), "type": genre}
        if genre == "VEC3":
            d |= {"min": a.min(0).tolist(), "max": a.max(0).tolist()}
        octets += a.tobytes()
        acces.append(d)
        return len(acces) - 1

    for m in surfaces:
        p, n, uv, c, f = m.tout()
        if m.nom != "rameaux":  # l'écorce lit sa couleur : l'ombre, en gris. Les rameaux y lisent ombre, vent et hasard.
            c[:, :3] = c[:, :1]
        attributs = {"POSITION": ranger(p, 34962, "VEC3"), "NORMAL": ranger(n, 34962, "VEC3"),
                     "TEXCOORD_0": ranger(uv, 34962, "VEC2"), "COLOR_0": ranger(c, 34962, "VEC4")}
        parties.append({"attributes": attributs, "indices": ranger(f, 34963, "SCALAR"), "material": len(parties)})
    nom = Path(chemin).stem
    tete = json.dumps({
        "asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": nom}],
        "meshes": [{"name": nom, "primitives": parties}], "materials": [{"name": m.nom} for m in surfaces],
        "accessors": acces, "bufferViews": vues, "buffers": [{"byteLength": len(octets)}]}).encode()
    tete += b" " * (-len(tete) % 4)
    octets += b"\0" * (-len(octets) % 4)
    Path(chemin).write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(tete) + len(octets))
                             + struct.pack("<II", len(tete), 0x4E4F534A) + tete
                             + struct.pack("<II", len(octets), 0x004E4942) + octets)
    print(nom, sum(len(m.tout()[4]) for m in surfaces) // 3, "triangles")


class Maille:
    def __init__(self, nom):
        self.nom, self.morceaux, self.n = nom, [], 0

    def ajouter(self, p, n, uv, c, f):
        n = np.asarray(n, float)
        n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        self.morceaux.append((np.asarray(p, float), n, np.asarray(uv, float), np.asarray(c, float),
                              np.asarray(f, int).reshape(-1) + self.n))
        self.n += len(p)

    def tout(self):
        r = [np.concatenate(x) for x in zip(*self.morceaux)]
        return [x.astype(np.float32) for x in r[:4]] + [r[4].astype(np.uint32)]


# --- L'image des rameaux --------------------------------------------------------------

def coller(toile, image, pied, angle, echelle, ton=1.0):
    """Pose une image dont la tige part du milieu du bas ; angle 0 : vers la droite (rad)."""
    h, l = image.shape[:2]
    im = Image.fromarray((np.clip(image, 0, 1) * 255).astype(np.uint8))
    ca, sa = np.cos(angle), np.sin(angle)
    # du point de la toile au point de l'image
    droite, bas = np.array([ca, -sa]), np.array([sa, ca])
    a = np.array([bas, -droite]) / echelle
    d = np.array([l / 2, h]) - a @ np.array(pied)
    im = np.asarray(im.transform((toile.shape[1], toile.shape[0]), Image.AFFINE,
                                 (a[0, 0], a[0, 1], d[0], a[1, 0], a[1, 1], d[1]), Image.BICUBIC), float) / 255
    k = np.clip(im[..., 3:], 0, 1)
    toile[..., :3] = toile[..., :3] * (1 - k) + np.clip(im[..., :3] / np.maximum(k, 0.02), 0, 1) * ton * k
    toile[..., 3:] = np.maximum(toile[..., 3:], k)


def tige(toile, points, gros, couleur):
    y, x = np.mgrid[0:toile.shape[0], 0:toile.shape[1]] + 0.5
    for (a, b, r) in zip(points[:-1], points[1:], np.linspace(gros, gros * 0.4, len(points) - 1)):
        v = b - a
        t = np.clip(((x - a[0]) * v[0] + (y - a[1]) * v[1]) / (v @ v), 0, 1)
        e = (np.hypot(x - a[0] - t * v[0], y - a[1] - t * v[1])) / r
        k = np.clip((1 - e) * r, 0, 1)[..., None]
        toile[..., :3] = toile[..., :3] * (1 - k) + np.array(couleur) * (1.25 - 0.6 * np.clip(e, 0, 1))[..., None] * k
        toile[..., 3:] = np.maximum(toile[..., 3:], k)


def decouper(sources, arbre, cases, teinte, saturation):
    d = sources / arbre
    c = np.asarray(Image.open(d / "textures" / f"{arbre}_twig_diff_1k.jpg").convert("RGB"), float) / 255
    a = np.asarray(Image.open(d / "alpha" / "twig_alpha.png").convert("L").resize(c.shape[1::-1], Image.LANCZOS), float) / 255
    gris = c.mean(2, keepdims=True)
    c = np.clip((gris + (c - gris) * saturation) * np.array(teinte), 0, 1)  # la teinte des arbres de la lande
    r = []
    for x0, y0, x1, y1, tour in cases:
        im = np.dstack([c, a])[y0:y1, x0:x1]
        taches, _ = label(im[..., 3] > 0.3)  # le brin seul : pas les morceaux d'écorce voisins
        garde = taches == np.bincount(taches[taches > 0]).argmax()
        im = np.dstack([im[..., :3], im[..., 3] * gaussian_filter(garde.astype(float), 1.0).clip(0, 0.5) * 2])
        im = np.rot90(im, tour)
        im = np.dstack([im[..., :3] * im[..., 3:], im[..., 3]])  # bords propres quand on le tourne
        r.append(im)
    return r


def rameau(alea, brins, long, large, nombre, taille, ouverture, bois):
    """Un petit rameau, tige à gauche : une branchette et ses brins, posés du fond vers le dessus."""
    l, h = int(long * DENSITE), int(large * DENSITE)
    toile = np.zeros((h, l, 4))
    axe = np.array([[t * l * 0.68, h / 2 + np.sin(t * 2.4 + alea.uniform(-1, 1)) * h * 0.05 * t] for t in np.linspace(0, 1, 7)])
    axe[0, 1] = h / 2
    poses = []
    for k in range(nombre):
        t = 0.12 + 0.88 * (k + 0.5) / nombre
        cote = -1 if k % 2 else 1
        angle = cote * ouverture * (1.15 - 0.75 * t) * alea.uniform(0.75, 1.2)
        pied = np.array([np.interp(t, np.linspace(0, 1, 7), axe[:, i]) for i in (0, 1)])
        branchette = pied + np.array([np.cos(angle), np.sin(angle)]) * h * 0.20 * (1 - t) * alea.uniform(0.5, 1.2)
        poses.append((pied, branchette, angle, taille * alea.uniform(0.8, 1.15)))
    for pied, bout, angle, grand in poses:
        if np.linalg.norm(bout - pied) > 2:
            tige(toile, np.array([pied, bout]), 2.2, bois)
        for ecart, ton in ((alea.uniform(-0.7, -0.35), 0.62), (alea.uniform(0.35, 0.7), 0.74), (0.0, 1.0)):
            b = brins[int(alea.integers(len(brins)))]
            coller(toile, b, bout, angle + ecart, grand * (0.85 if ecart else 1.0) * DENSITE / b.shape[0], ton * alea.uniform(0.88, 1.1))
    tige(toile, axe, 4.0, bois)
    b = brins[0]
    coller(toile, b, axe[-1], 0.0, taille * DENSITE / b.shape[0])
    return toile


def image_des_rameaux(sources, nues, sortie):
    alea = np.random.default_rng(4)
    toile, places = np.zeros((HAUT, LARGE, 4)), {}
    pin = decouper(sources, "pine_tree_01", [(34, 42, 226, 454, 0), (664, 346, 962, 532, 1)], (1.02, 1.18, 1.05), 0.62)
    sapin = decouper(sources, "fir_tree_01", [(316, 408, 660, 800, 0), (650, 460, 985, 845, 0), (665, 40, 965, 382, 0)], (0.86, 0.90, 0.80), 0.72)
    familles = {
        "pin": [rameau(alea, pin, 0.66, 0.47, n, 0.19, 0.95, (0.16, 0.12, 0.085)) for n in (6, 8, 7, 6)],
        "sapin": [rameau(alea, sapin, 0.66, 0.47, n, 0.22, 0.85, (0.15, 0.105, 0.07)) for n in (5, 6, 5, 6)],
    }
    z = np.load(nues)
    familles["nu"] = []
    for k in (1, 3, 4, 5):
        a = z[f"{k}_plat"].astype(float) / 255
        s = min(460 / a.shape[1], 340 / a.shape[0])
        im = Image.fromarray(np.dstack([a[..., :3] * a[..., 3:], a[..., 3]]).__mul__(255).astype(np.uint8))
        a = np.asarray(im.resize((int(a.shape[1] * s), int(a.shape[0] * s)), Image.LANCZOS), float) / 255
        familles["nu"].append(np.dstack([np.clip(a[..., :3] / np.maximum(a[..., 3:], 0.02), 0, 1), np.clip(a[..., 3] * 1.7, 0, 1)]))
    for ligne, (famille, images) in enumerate(familles.items()):
        for k, im in enumerate(images):
            x, y = 100 + k * 480, 4 + ligne * 340
            im = im[:334]
            toile[y:y + im.shape[0], x:x + im.shape[1]] = im
            places.setdefault(famille, []).append((x / LARGE, y / HAUT, (x + im.shape[1]) / LARGE, (y + im.shape[0]) / HAUT,
                                                   im.shape[1] / DENSITE, im.shape[0] / DENSITE))
    ecorce = np.asarray(Image.open(sources / "bark_willow_02/textures/bark_willow_02_diff_1k.jpg").convert("RGB"), float) / 255
    gris = ecorce.mean(2, keepdims=True)
    toile[:, :80, :3] = (gris + (ecorce - gris) * 0.4)[:, 300:380] * np.array([0.42, 0.37, 0.33])
    toile[:, :80, 3] = 1
    # Couleur de la feuille la plus proche sous les vides : pas de liseré quand l'image rétrécit.
    plein = toile[..., 3] > 0.35
    i = distance_transform_edt(~plein, return_distances=False, return_indices=True)
    couleur = toile[i[0], i[1], :3]
    flou = np.dstack([gaussian_filter(couleur[..., k], 2.0) for k in range(3)])
    couleur = np.clip(couleur + (couleur - flou) * 0.5, 0, 1)
    image = Image.fromarray((np.dstack([couleur, np.clip(toile[..., 3], 0, 1)]) * 255).astype(np.uint8))
    image.save(sortie / "rameaux.webp", quality=88, method=6, exact=True)
    return places


# --- Les arbres ------------------------------------------------------------------------

def tube(m, points, rayons, cotes, uv, couleur, souple=None, pas=0.9, tour=0.0, cannele=0.0, vrille=0.0):
    """Un tronc ou une branche. uv « atlas » : dans la bande d'écorce de l'image des rameaux."""
    points = np.asarray(points, float)
    direction = np.gradient(points, axis=0)
    direction /= np.linalg.norm(direction, axis=1, keepdims=True)
    appui = np.array([1.0, 0, 0]) if abs(direction[0][0]) < 0.8 else np.array([0, 0, 1.0])
    long = np.r_[0, np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))]
    p, n, t, c = [], [], [], []
    tours = max(1, round(2 * np.pi * rayons[0] / pas))
    for k, (o, d, r) in enumerate(zip(points, direction, rayons)):
        u = np.cross(d, appui)
        u /= np.linalg.norm(u)
        v = np.cross(d, u)
        appui = np.cross(u, d)
        a = np.linspace(0, 2 * np.pi, cotes + 1)
        s = 3 * a + vrille * long[k] + tour
        rr = r * (1 + cannele * (np.cos(s) + 0.45 * np.cos(5 * a - vrille * 0.7 * long[k])))
        creux = np.clip(0.75 + 0.35 * np.cos(s), 0.35, 1) if cannele else np.ones(cotes + 1)
        rond = np.cos(a)[:, None] * u + np.sin(a)[:, None] * v
        cote = -np.sin(a)[:, None] * u + np.cos(a)[:, None] * v
        p.append(o + rond * rr[:, None])
        n.append(rond + cote * (3 * cannele * np.sin(s))[:, None])
        t.append(np.c_[a / (2 * np.pi) * 76 / LARGE + 2 / LARGE, np.full(cotes + 1, (long[k] * 0.45) % 1)] if uv == "atlas"
                 else np.c_[a / (2 * np.pi) * tours, np.full(cotes + 1, -long[k] / pas)])
        c.append(np.c_[creux * couleur[k], np.full(cotes + 1, 0 if souple is None else souple[k]),
                       np.full(cotes + 1, 0.5), np.ones(cotes + 1)])
    f = []
    for k in range(len(points) - 1):
        for i in range(cotes):
            a, b = k * (cotes + 1) + i, (k + 1) * (cotes + 1) + i
            f += [a, a + 1, b, a + 1, b + 1, b]
    m.ajouter(np.concatenate(p), np.concatenate(n), np.concatenate(t), np.concatenate(c), f)


def feuille(m, alea, pied, avance, dessus, place, echelle, ombre, souple, axe, tombe=0.12):
    """Un rameau : six points, plié le long de sa tige et courbé vers le bas."""
    u0, v0, u1, v1, long, large = place
    avance = avance / np.linalg.norm(avance)
    cote = np.cross(avance, dessus)
    cote /= np.linalg.norm(cote)
    dessus = np.cross(cote, avance)
    long, large = long * echelle, large * echelle
    p, n, t, c = [], [], [], []
    hasard = alea.random()
    for a in (0.0, 0.5, 1.0):
        o = pied + avance * long * a - np.array([0, 1.0, 0]) * tombe * long * a * a
        for b in (-1, 0, 1):
            p.append(o + cote * b * large / 2 - dessus * abs(b) * large * 0.13)
            dehors = (p[-1] - axe) * np.array([1, 0, 1])
            n.append(dessus * 0.75 + cote * b * 0.35 + dehors / max(np.linalg.norm(dehors), 0.05) * 0.55 + np.array([0, 0.35, 0]))
            t.append((u0 + (u1 - u0) * a, (v0 + v1) / 2 + b * (v1 - v0) / 2))
            c.append((np.clip(ombre * (0.72 + 0.33 * a), 0, 1), souple * (0.6 + 0.4 * a), hasard, 1))
    f = []
    for k in (0, 3):
        for b in (0, 1):
            f += [k + b, k + b + 3, k + b + 1, k + b + 1, k + b + 3, k + b + 4]
    m.ajouter(p, n, t, c, f)


def pin(nom, lande, places, sortie):
    essence, branches, moignons = PINS[nom]
    alea = np.random.default_rng(len(nom))
    a = lire(lande / f"{nom}.glb")
    p, coul = a["POSITION"], a["COLOR_0"]
    debut = len(p) - branches * 10 - 3 * 6 - moignons * 10
    assert debut % ANNEAU == 0, "les arbres de la lande ont changé de forme"
    ecorce, vert = Maille("ecorce"), Maille("rameaux")
    # le tronc : le même, avec une vraie écorce qui se répète
    n_etages = debut // ANNEAU
    tours = 3 if "vieux" in nom else 2
    for e in range(n_etages):
        s = slice(e * ANNEAU, (e + 1) * ANNEAU)
        u = np.tile(np.linspace(0, tours, COTES), 2)
        f = [[i, i + COTES, i + 1, i + 1, i + COTES, i + COTES + 1] for i in range(COTES - 1)]
        ecorce.ajouter(p[s], a["NORMAL"][s], np.c_[u, -p[s][:, 1] / 0.8], coul[s], f)
    haut = p[:, 1].max()

    def garnir(q, gros, ombre0, nue=False):
        """q : les six points du panneau d'une branche de la lande."""
        axe = (q[0::2] + q[1::2]) / 2
        long = np.linalg.norm(axe[2] - axe[0])
        t = np.linspace(0, 1, 5)
        courbe = np.stack([np.interp(t, (0, 0.5, 1), axe[:, i]) for i in range(3)], 1)
        noueux = alea.normal(0, 0.022 * long, (5, 3))
        noueux[0] = 0
        courbe = courbe + noueux
        souple = 0.02 + 0.55 * t ** 2
        tube(vert, courbe, np.maximum(gros * (1 - 0.8 * t), 0.006), 5, "atlas", ombre0 + (1 - ombre0) * t, souple)
        pied = lambda x: np.array([np.interp(x, t, courbe[:, i]) for i in range(3)])
        avant = (courbe[-1] - courbe[0]) / long
        travers = np.cross(avant, [0, 1.0, 0])
        travers /= max(np.linalg.norm(travers), 1e-6)
        famille = places["nu" if nue else essence]
        nombre = 2 if nue else int(np.clip(round(long * (10 if essence == "sapin" else 7.5)), 6, 15))
        for k in range(nombre):
            x = 1.0 if k == nombre - 1 else 0.16 + 0.80 * (k + 0.4) / nombre
            cote = 0.0 if x == 1.0 else (1 if k % 2 else -1) * (1.05 - 0.45 * x) * alea.uniform(0.7, 1.2)
            sens = avant * np.cos(cote) + travers * np.sin(cote) + np.array([0, alea.uniform(-0.12, 0.42), 0])
            dessus = np.array([0, 1.0, 0]) + travers * alea.normal(0, 0.38 + 0.3 * x) + avant * alea.normal(-0.15, 0.2)
            grand = alea.uniform(0.85, 1.2) * np.clip(long / 1.5, 0.62, 1.1) * (1.12 - 0.22 * x) * (1.18 if essence == "sapin" else 1.0)
            hauteur = pied(x)[1] / haut
            ombre = (ombre0 + (1 - ombre0) * x ** 0.8) * (0.78 + 0.22 * hauteur)
            feuille(vert, alea, pied(max(x - 0.04, 0)), sens, dessus, famille[int(alea.integers(len(famille)))],
                    grand * (0.8 if nue else 1), ombre, 0.05 + 0.6 * x * x, np.array([0, pied(x)[1], 0]))

    for k in range(branches):
        garnir(p[debut + k * 10:debut + k * 10 + 6], 0.036, 0.25)
    fleche = debut + branches * 10
    for k in range(3):
        garnir(p[fleche + k * 6:fleche + k * 6 + 6], 0.016, 0.8)
    for k in range(moignons):
        q = fleche + 18 + k * 10
        garnir(p[q:q + 6], 0.022, 0.7, nue=True)
    ecrire(sortie / f"{nom}_pres.glb", [ecorce, vert])


def mort(places, sortie, leger=False):
    """Un pin tué par le vent : tronc vrillé, droit jusqu'à hauteur d'homme (c'est là qu'on le touche)."""
    alea = np.random.default_rng(23)
    ecorce, fin = Maille("bois_mort"), Maille("rameaux")
    vent = np.array([0.86, 0, 0.5])

    def pousser(o, sens, long, gros, etage):
        pas = 7 if etage == 0 else 5
        pts, d = [np.array(o, float)], sens / np.linalg.norm(sens)
        for k in range(pas):
            coude = alea.normal(0, (0.10, 0.34, 0.42)[min(etage, 2)], 3)
            d = d + coude + (vent * 0.16 + np.array([0, 0.10, 0]) if etage else vent * 0.05 * max(k - 2, 0))
            d /= np.linalg.norm(d)
            pts.append(pts[-1] + d * long / pas)
        t = np.linspace(0, 1, pas + 1)
        r = gros * (1 - (0.52 if etage == 0 else 0.72) * t)
        if etage == 0:
            r = r * (1 + 0.85 * np.exp(-t * 14))
        tube(ecorce, pts, r, ((7, 4, 3) if leger else (14, 7, 5))[min(etage, 2)], "ecorce", np.full(pas + 1, 1.0) * np.where(t < 0.1, 0.7, 1.0),
             pas=0.7, tour=etage * 1.3, cannele=(0.13, 0.08, 0.0)[min(etage, 2)], vrille=(2.6, 3.4, 0)[min(etage, 2)])
        ici = lambda x: np.array([np.interp(x, t, np.array(pts)[:, i]) for i in range(3)])
        if etage < 2:
            for k in range((7, 3)[etage]):
                x = (0.40 + 0.60 * (k + 0.5) / 7) if etage == 0 else (0.35 + 0.6 * (k + 0.5) / 3)
                a = k * 2.4 + alea.normal(0, 0.4)
                cote = np.array([np.cos(a), alea.uniform(0.0, 0.8), np.sin(a)]) + vent * 0.45
                pousser(ici(x), cote, long * ((0.50, 0.55)[etage]) * alea.uniform(0.6, 1.05), np.interp(x, t, r) * 0.55, etage + 1)
        if etage:
            for k in range(3 if etage == 2 else 2):
                x = (0.55, 0.8, 1.0)[k] if etage == 2 else (0.75, 1.0)[k]
                sens2 = d + alea.normal(0, 0.45, 3)
                famille = places["nu"]
                feuille(fin, alea, ici(x), sens2, np.array([0, 1.0, 0]) + alea.normal(0, 0.5, 3), famille[int(alea.integers(4))],
                        alea.uniform(0.75, 1.15), 0.95, 0.05 + 0.25 * x, np.array([0, ici(x)[1], 0]), tombe=0.0)

    pousser((0, -0.35, 0), np.array([0.02, 1.0, 0.0]), 4.3, 0.225, 0)
    ecrire(sortie / ("mort_tordu_leger.glb" if leger else "mort_tordu.glb"), [ecorce] if leger else [ecorce, fin])


def image_de_l_ecorce(sources, sortie):
    d = sources / "bark_willow_02/textures"
    c = np.asarray(Image.open(d / "bark_willow_02_diff_1k.jpg").convert("RGB"), float) / 255
    gris = c.mean(2, keepdims=True)
    flou = gaussian_filter(gris[..., 0], 60, mode="wrap")[..., None]
    c = np.clip((gris + (c - gris) * 0.55) / flou * 0.40, 0, 1)  # sans grandes taches : elle se répète
    Image.fromarray((c * 255).astype(np.uint8)).save(sortie / "ecorce.webp", quality=84, method=6)
    Image.open(d / "bark_willow_02_nor_gl_1k.jpg").convert("RGB").save(sortie / "ecorce_relief.webp", quality=90, method=6)


def main():
    lande, sources, nues, sortie = map(Path, sys.argv[1:5])
    places = image_des_rameaux(sources, nues, sortie)
    image_de_l_ecorce(sources, sortie)
    for nom in PINS:
        pin(nom, lande, places, sortie)
    mort(places, sortie)
    mort(places, sortie, leger=True)


if __name__ == "__main__":
    main()
