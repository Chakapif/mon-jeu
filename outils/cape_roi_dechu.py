"""La cape du roi déchu : un vrai drap qui tombe, puis déchiré.

    python3 outils/cape_roi_dechu.py entree.glb sortie.glb [drap.npy]

Remplace seulement le morceau « cape » de assets/boss_final/roi_dechu/roi_dechu.glb. Les os, le
reste du corps et les images ne changent pas d'un octet. Demande bpy (Blender 4.5) et numpy.
drap.npy garde le tissu tombé : s'il existe, il est relu, et l'essai suivant prend une seconde.

1. Blender laisse tomber un tissu deux fois trop large, froncé aux épaules : il fait ses plis seul.
2. On garde ces plis, posés sur la forme que ses douze os connaissent (la fonction « forme »).
3. Le bas est coupé en lambeaux dans la maille : le contour du jeu suit donc les déchirures.

COLOR_0 : rouge, 0 au creux d'un pli et 1 sur son arête ; vert, 0 au bord déchiré et 1 au milieu.
TEXCOORD_1 : la place du point au repos, comme les autres morceaux (corps_sorcier.gdshader).
"""
import json
import math
import os
import struct
import sys

import numpy as np

LARGE, HAUT = 110, 84        # points du tissu simulé
COLONNES, LIGNES = 80, 56     # carrés de la cape du jeu
IMAGES = 110                  # durée de la chute
GRAINE = 11
# Où il se déchire : place en travers (0 à 1), et hauteur où la fente commence (1 : tout en bas).
FENTES = [(0.11, 0.60), (0.20, 0.72), (0.33, 0.52), (0.45, 0.76), (0.57, 0.80), (0.66, 0.48), (0.79, 0.70), (0.91, 0.58)]
# Où s'arrête chaque lambeau.
FINS = [0.80, 0.94, 0.88, 1.0, 0.95, 0.99, 0.87, 0.96, 0.77]


def forme(u, v):
    """Le drap sans pli, dans le repère du jeu (y en haut, dos vers -z). u : -1 à 1 ; v : 0 à 1."""
    k = 0.004686  # mètres par unité du modèle d'origine
    x = u * (96 + 104 * v ** 0.8) * k / 2
    recul = (34 + 60 * v ** 1.3 - (1 - v) ** 3 * u ** 2 * 96 * 0.28) * k
    haut = (338 - 328 * v - np.abs(u) ** 3 * (1 - v) * 9.6) * k + 0.0171
    return np.stack([x, haut, -recul], -1)


def tomber():
    """Le tissu simulé : (HAUT, LARGE, 3), x en travers, y vers l'arrière, z en haut."""
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    hasard = np.random.default_rng(GRAINE)
    u, v = np.meshgrid(np.linspace(-1, 1, LARGE), np.linspace(0, 1, HAUT))
    x = u * (0.5 + 0.45 * v)
    y = 0.01 * np.sin(u * 23 + 1.3) + 0.004 * hasard.standard_normal(u.shape)
    points = np.stack([x, y, 1.65 * (1 - v)], -1).reshape(-1, 3)
    carres = [(a, a + 1, a + LARGE + 1, a + LARGE) for j in range(HAUT - 1) for a in range(j * LARGE, j * LARGE + LARGE - 1)]
    maille = bpy.data.meshes.new("drap")
    maille.from_pydata(points.tolist(), [], carres)
    drap = bpy.data.objects.new("drap", maille)
    scene.collection.objects.link(drap)
    bpy.context.view_layer.objects.active = drap
    # Le haut se fronce : des plis inégaux, serrés près des épaules, larges au milieu du dos.
    drap.shape_key_add(name="Basis")
    fronce = drap.shape_key_add(name="fronce")
    haut = np.linspace(-1, 1, LARGE)
    phase = haut * 24 + 1.7 * np.sin(haut * 3.1 + 0.6) + 0.9 * np.sin(haut * 7.3)
    prof = 0.016 + 0.012 * np.abs(haut) + 0.006 * np.sin(haut * 5 + 1)
    for i in range(LARGE):
        fronce.data[i].co = (haut[i] * 0.235, prof[i] * math.sin(phase[i]) - 0.05 * haut[i] ** 2, 1.65 - 0.05 * haut[i] ** 2)
    fronce.value = 0.0
    fronce.keyframe_insert("value", frame=1)
    fronce.value = 1.0
    fronce.keyframe_insert("value", frame=45)
    tenu = drap.vertex_groups.new(name="tenu")
    tenu.add(list(range(LARGE)), 1.0, "REPLACE")
    tissu = drap.modifiers.new("tissu", "CLOTH")
    r = tissu.settings
    r.quality = 6
    r.mass = 0.35
    r.tension_stiffness = r.compression_stiffness = 18
    r.shear_stiffness = 6
    r.bending_stiffness = 0.35
    r.air_damping = 1.5
    r.vertex_group_mass = "tenu"
    c = tissu.collision_settings
    c.use_self_collision = True
    c.self_distance_min = 0.008
    c.collision_quality = 2
    # Un souffle inégal : sinon tous les plis tomberaient pareil.
    for lieu, force, taille in (((0, -2, 0.6), 14, 0.5), ((1.5, 1, 0.4), -9, 0.35)):
        bpy.ops.object.effector_add(type="TURBULENCE", location=lieu)
        champ = bpy.context.object.field
        champ.strength, champ.size, champ.flow = force, taille, 0.4
    tissu.point_cache.frame_end = IMAGES
    scene.frame_end = IMAGES
    for image in range(1, IMAGES + 1):
        scene.frame_set(image)
        if image % 10 == 0:
            print("IMAGE", image, flush=True)
    vu = drap.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    rendu = np.empty(len(vu.vertices) * 3)
    vu.vertices.foreach_get("co", rendu)
    return rendu.reshape(HAUT, LARGE, 3)


def flou(a, pas, axe):
    """Moyenne glissante en cloche ; aux bords, la surface se prolonge tout droit."""
    n = min(int(pas * 3), a.shape[axe] - 1)
    k = np.exp(-0.5 * (np.arange(-n, n + 1) / pas) ** 2)
    k /= k.sum()
    a = np.moveaxis(a, axe, 0)
    large = np.concatenate([2 * a[:1] - a[n:0:-1], a, 2 * a[-1:] - a[-2:-n - 2:-1]])
    rendu = sum(k[i] * large[i:i + a.shape[0]] for i in range(2 * n + 1))
    return np.moveaxis(rendu, 0, axe)


def dos(g, corps):
    """Le dos de l'armure : la profondeur la plus en arrière, sur une grille de 1 cm (x de -0,4 à 0,4 ; y de 0 à 2)."""
    fond = np.full((200, 80), 9.0)
    for morceau in ("armure", "tissu"):
        m = next(m for m in g["meshes"] if m["name"] == morceau)["primitives"][0]
        points = tableau_de(g, corps, m["attributes"]["POSITION"], "<f4", 3)
        rangs = tableau_de(g, corps, m["indices"], "<u2", 1).reshape(-1, 3)
        # Chaque triangle est semé de points : plus court que de le dessiner, et assez fin.
        for a in np.linspace(0, 1, 9):
            for b in np.linspace(0, 1 - a, 9):
                q = points[rangs[:, 0]] * (1 - a - b) + points[rangs[:, 1]] * a + points[rangs[:, 2]] * b
                i, j = ((q[:, 0] + 0.4) * 100).astype(int), (q[:, 1] * 100).astype(int)
                dedans = (i >= 0) & (i < 80) & (j >= 0) & (j < 200)
                np.minimum.at(fond, (j[dedans], i[dedans]), q[dedans, 2])
    return fond


def tableau_de(g, corps, accesseur, genre, largeur):
    a = g["accessors"][accesseur]
    debut = g["bufferViews"][a["bufferView"]].get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.frombuffer(corps, genre, a["count"] * largeur, debut).reshape(-1, largeur)


def poser_sur_le_dos(points, fond):
    """Le haut de la cape passe par-dessus l'armure, plis compris ; son ourlet rentre dessous."""
    v = np.linspace(0, 1, HAUT)[:, None]
    i = np.clip((points[..., 0] + 0.4) * 100, 0, 79).astype(int)
    j = np.clip(points[..., 1] * 100, 0, 199).astype(int)
    trop = np.clip(points[..., 2] - (fond[j, i] - 0.012), 0, 0.09) * np.clip((0.55 - v) / 0.2, 0, 1)
    large = np.max([np.roll(np.roll(trop, a, 0), b, 1) for a in range(-3, 4) for b in range(-5, 6)], 0)
    pousse = np.clip(flou(flou(large, 4, 1), 3, 0), 0, 0.09)
    points[..., 2] -= pousse
    points[..., 2] += 0.07 * np.clip(1 - v / 0.035, 0, 1) ** 2


def plisser(simule, fond):
    """La forme du jeu avec les plis du tissu, sa normale et ses creux, en grille fine."""
    drap = np.stack([simule[..., 0], simule[..., 2], -simule[..., 1]], -1)
    drap = flou(flou(drap, 1.0, 1), 3.0, 0)  # les plis restent, le grain du calcul s'en va
    plis = drap - flou(flou(drap, LARGE * 0.10, 1), HAUT * 0.10, 0)
    u, v = np.meshgrid(np.linspace(-1, 1, LARGE), np.linspace(0, 1, HAUT))
    plis *= (0.55 + 0.45 * np.clip(v * 3, 0, 1))[..., None]
    plis[..., 1] *= 0.5
    plis = np.clip(plis, -0.11, 0.11)
    points = forme(u, v) + plis
    # Les deux bords rentrent vers le corps, et ne tombent pas droit.
    bord = np.clip((np.abs(u) - 0.78) / 0.22, 0, 1) ** 2
    points[..., 2] += bord * (0.03 + 0.05 * v)
    points[..., 0] += np.sign(u) * bord * (0.05 * np.sin(v * 7 + u * 2) * v - 0.02)
    poser_sur_le_dos(points, fond)
    normale = np.cross(np.gradient(points, axis=1), np.gradient(points, axis=0))
    normale /= np.linalg.norm(normale, axis=-1, keepdims=True) + 1e-9
    if normale[..., 2].mean() > 0:
        normale = -normale
    # Au creux d'un pli, le tissu est plus près du corps que ses voisins.
    sorti = -(points[..., 2] - flou(points[..., 2], LARGE * 0.035, 1))
    creux = np.clip(0.5 + sorti / (2.6 * sorti.std() + 1e-9) * 0.5, 0, 1)
    return points, normale, creux


def lire(grille, u, v):
    """La grille fine, entre ses points."""
    h, l = grille.shape[:2]
    x, y = np.clip(u, 0, 1) * (l - 1), np.clip(v, 0, 1) * (h - 1)
    i, j = np.minimum(x.astype(int), l - 2), np.minimum(y.astype(int), h - 2)
    a, b = x - i, y - j
    if grille.ndim == 3:
        a, b = a[..., None], b[..., None]
    return (grille[j, i] * (1 - a) + grille[j, i + 1] * a) * (1 - b) + (grille[j + 1, i] * (1 - a) + grille[j + 1, i + 1] * a) * b


def dechirer():
    """La maille : (u, v) de chaque point, sa distance au bord, et les triangles."""
    hasard = np.random.default_rng(GRAINE)
    bords = [0.0] + [f[0] for f in FENTES] + [1.0]
    debuts = [0.18] + [f[1] for f in FENTES] + [0.12]  # les côtés s'usent plus haut
    crans = [np.interp(np.linspace(0, 1, LIGNES + 1), np.linspace(0, 1, 38), hasard.random(38) ** 2) for _ in range(2 * len(bords))]
    uv, loin, triangles = [], [], []
    connus = {}

    def ouvert(k, v):
        """De combien la fente k est ouverte à cette hauteur."""
        return max(v - debuts[k], 0.0) / (1 - debuts[k])

    for bande in range(len(bords) - 1):
        a, b = bords[bande], bords[bande + 1]
        n = max(round((b - a) * COLONNES), 3)
        rangs = {}
        for j in range(LIGNES + 1):
            v = j / LIGNES
            g, d = ouvert(bande, v), ouvert(bande + 1, v)
            cote = 0.35 if bande == 0 else 1.0
            gauche = a + min(g * 4, 1) * (0.006 + 0.022 * g + 0.048 * crans[2 * bande][j]) * cote
            cote = 0.35 if bande == len(bords) - 2 else 1.0
            droite = b - min(d * 4, 1) * (0.006 + 0.022 * d + 0.048 * crans[2 * bande + 1][j]) * cote
            fin = FINS[bande]
            # Il finit en pointe, une fois libre des deux côtés : avant, il tirerait son voisin.
            libre = max(debuts[bande], debuts[bande + 1], fin - 0.26)
            pointe = np.clip((v - libre) / (fin - libre), 0, 1) ** 1.25
            milieu = a + (b - a) * (0.3 + 0.4 * crans[2 * bande][0])
            gauche, droite = gauche + (milieu - gauche) * pointe, droite + (milieu - droite) * pointe
            # Jamais plus étroit que 1 cm avant sa pointe : il se couperait en deux.
            manque = max(0.012 * (1 - pointe) - (droite - gauche), 0.0) / 2
            gauche, droite = gauche - manque, droite + manque
            for i in range(n + 1):
                t = i / n
                soude = (i == 0 and g == 0 and bande > 0) or (i == n and d == 0 and bande < len(bords) - 2)
                cle = (bande if i == 0 else bande + 1, j) if soude else None
                if cle in connus:
                    rangs[i, j] = connus[cle]
                    continue
                rangs[i, j] = len(uv)
                if soude:
                    connus[cle] = len(uv)
                uv.append((gauche + (droite - gauche) * t, v))
                a_gauche = (t * (droite - gauche)) if g > 0 or bande == 0 else 1.0
                a_droite = ((1 - t) * (droite - gauche)) if d > 0 or bande == len(bords) - 2 else 1.0
                loin.append(min(a_gauche, a_droite, max(fin - v, 0.0) * 1.5) / 0.035)
        for j in range(LIGNES):
            if (j + 1) / LIGNES > FINS[bande] + 0.5 / LIGNES:
                break
            for i in range(n):
                p, q, r, s = rangs[i, j], rangs[i + 1, j], rangs[i + 1, j + 1], rangs[i, j + 1]
                triangles += [(p, q, r), (p, r, s)] if (i + j) % 2 else [(p, q, s), (q, r, s)]
    triangles = np.array(triangles)
    gardes, triangles = np.unique(triangles, return_inverse=True)
    return np.array(uv)[gardes], np.clip(np.array(loin)[gardes], 0, 1), triangles.reshape(-1, 3)


def peser(u, v, noms):
    """Les quatre os de chaque point : les mêmes parts que la première cape."""
    os_, poids = np.zeros((len(u), 4), np.uint8), np.zeros((len(u), 4), np.float32)
    for n in range(len(u)):
        a, f = (u[n] * 2 - 1) / 0.7, v[n] * 4 - 0.5
        parts = {}
        for k, w in ((0, min(max(-a, 0), 1)), (1, max(1 - abs(a), 0)), (2, min(max(a, 0), 1))):
            for i, x in ((math.floor(f), 1 - f + math.floor(f)), (math.floor(f) + 1, f - math.floor(f))):
                if w * x > 0:
                    nom = "chest" if i < 0 else "cape_%d_%d" % (k, min(i, 3))
                    parts[nom] = parts.get(nom, 0) + w * x
        ranges = sorted(parts.items(), key=lambda p: -p[1])[:4]
        somme = sum(p[1] for p in ranges)
        for i, (nom, w) in enumerate(ranges):
            os_[n, i], poids[n, i] = noms.index(nom), w / somme
    return os_, poids


def remplacer(entree, sortie, donnees, indices):
    """Écrit le GLB avec la nouvelle cape. Les anciennes données de la cape s'en vont."""
    brut = open(entree, "rb").read()
    n = struct.unpack("<I", brut[12:16])[0]
    g, corps = json.loads(brut[20:20 + n]), brut[28 + n:]
    morceau = next(m for m in g["meshes"] if m["name"] == "cape")["primitives"][0]
    vieux = {g["accessors"][a]["bufferView"] for a in [*morceau["attributes"].values(), morceau["indices"]]}
    morceaux, place = [], 0

    def ranger(octets):
        nonlocal place
        octets += b"\0" * (-len(octets) % 4)
        morceaux.append(octets)
        place += len(octets)
        return place - len(octets)

    for i, vue in enumerate(g["bufferViews"]):
        if i not in vieux:
            debut = vue.get("byteOffset", 0)
            vue["byteOffset"] = ranger(corps[debut:debut + vue["byteLength"]])
    libres = sorted(vieux)

    def poser(tableau, genre, code, cible, place_accesseur=None, normalise=False):
        octets = tableau.tobytes()
        vue = {"buffer": 0, "byteOffset": ranger(octets), "byteLength": len(octets), "target": cible}
        if libres:
            rang = libres.pop(0)
            g["bufferViews"][rang] = vue
        else:
            rang = len(g["bufferViews"])
            g["bufferViews"].append(vue)
        acces = {"bufferView": rang, "componentType": code, "count": len(tableau), "type": genre}
        if normalise:
            acces["normalized"] = True
        if genre == "VEC3":
            acces["min"], acces["max"] = tableau.min(0).tolist(), tableau.max(0).tolist()
        if place_accesseur is None:
            g["accessors"].append(acces)
            return len(g["accessors"]) - 1
        g["accessors"][place_accesseur] = acces
        return place_accesseur

    for nom, (tableau, genre, code) in donnees.items():
        morceau["attributes"][nom] = poser(tableau, genre, code, 34962, morceau["attributes"].get(nom), nom == "COLOR_0")
    morceau["indices"] = poser(indices.reshape(-1).astype(np.uint16), "SCALAR", 5123, 34963, morceau["indices"])
    g["buffers"][0]["byteLength"] = place
    texte = json.dumps(g, separators=(",", ":")).encode()
    texte += b" " * (-len(texte) % 4)
    with open(sortie, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(texte) + place))
        f.write(struct.pack("<I4s", len(texte), b"JSON") + texte)
        f.write(struct.pack("<I4s", place, b"BIN\0"))
        f.writelines(morceaux)


def main():
    entree, sortie = sys.argv[1:3]
    garde = sys.argv[3] if len(sys.argv) > 3 else ""
    if garde and os.path.exists(garde):
        drap = np.load(garde)
    else:
        drap = tomber()
        if garde:
            np.save(garde, drap)
    brut = open(entree, "rb").read()
    n = struct.unpack("<I", brut[12:16])[0]
    g = json.loads(brut[20:20 + n])
    points, normales, creux = plisser(drap, dos(g, brut[28 + n:]))
    uv, loin, triangles = dechirer()
    u, v = uv[:, 0], uv[:, 1]
    p, n = lire(points, u, v), lire(normales, u, v)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    # Dans le même sens que l'ancienne : la face est celle du dos.
    face = np.cross(p[triangles[:, 1]] - p[triangles[:, 0]], p[triangles[:, 2]] - p[triangles[:, 0]])
    if (face * n[triangles[:, 0]]).sum() < 0:
        triangles = triangles[:, ::-1]
    noms = [g["nodes"][j]["name"] for j in g["skins"][0]["joints"]]
    os_, poids = peser(u, v, noms)
    couleurs = np.stack([lire(creux, u, v), loin, np.ones_like(u), np.ones_like(u)], -1)
    f = np.float32
    remplacer(entree, sortie, {
        "POSITION": (p.astype(f), "VEC3", 5126),
        "NORMAL": (n.astype(f), "VEC3", 5126),
        "TEXCOORD_0": (uv.astype(f), "VEC2", 5126),
        "TEXCOORD_1": (np.stack([p[:, 0] - 0.6 * p[:, 2], p[:, 1]], -1).astype(f), "VEC2", 5126),
        "JOINTS_0": (os_, "VEC4", 5121),
        "WEIGHTS_0": (poids, "VEC4", 5126),
        "COLOR_0": ((couleurs * 255).round().astype(np.uint8), "VEC4", 5121),
    }, triangles)
    print("CAPE %d points, %d triangles, de %s à %s" % (len(p), len(triangles), p.min(0).round(3), p.max(0).round(3)))


if __name__ == "__main__":
    main()
