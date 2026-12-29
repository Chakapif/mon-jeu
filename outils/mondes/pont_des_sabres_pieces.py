"""Bâtit les pièces du pont des mille sabres : le pont, trois sabres, le naginata.

    python3 outils/mondes/pont_des_sabres_pieces.py <dossier de sortie>

Il faut Blender en module Python (bpy) et numpy. Mêmes formes que dans les images choisies par
l'équipe, avec bien moins de triangles. Rien n'est pris ailleurs. Pas d'image ici : le jeu pose les
matières (piece_lune.gdshader). Couleur des points : rouge = métal, vert = ombre des creux.
"""
import math
import os
import sys

import bpy
import numpy as np

SORTIE = sys.argv[1]
LONG, LARGE, FLECHE = 34.0, 5.2, 3.2
_CASES = np.random.default_rng(7).random((64, 64, 64)).astype("f")


def bruit(p):
    p = np.asarray(p, "f")
    i = np.floor(p).astype(int)
    f = p - i
    f = f * f * (3 - 2 * f)
    total = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                poids = (f[..., 0] if a else 1 - f[..., 0]) * (f[..., 1] if b else 1 - f[..., 1]) * (f[..., 2] if c else 1 - f[..., 2])
                total = total + poids * _CASES[(i[..., 0] + a) % 64, (i[..., 1] + b) % 64, (i[..., 2] + c) % 64]
    return total * 2 - 1


class Tas:
    """Des morceaux (points, faces, part de métal) réunis en un seul modèle."""

    def __init__(self):
        self.points, self.faces, self.metal, self.n = [], [], [], 0

    def poser(self, v, f, metal=0.0):
        v = np.asarray(v, "f")
        self.points.append(v)
        self.faces += [tuple(int(i) + self.n for i in face) for face in f]
        self.metal.append(np.full(len(v), metal, "f") if np.isscalar(metal) else np.asarray(metal, "f"))
        self.n += len(v)


def tourner(v, axe, degres):
    v = np.array(v, "f")
    i, j = {"y": (2, 0), "z": (0, 1)}[axe]
    c, s = math.cos(math.radians(degres)), math.sin(math.radians(degres))
    v[:, i], v[:, j] = v[:, i] * c - v[:, j] * s, v[:, i] * s + v[:, j] * c
    return v


def poutre_carree(taille, coupes, arrondi, usure, graine):
    """Un bloc le long de l'axe le plus long, aux arêtes abattues, un peu gauchi par l'usure."""
    axe = int(np.argmax(taille))
    a, b = [k for k in range(3) if k != axe]
    h = np.array(taille, "f") / 2
    r = arrondi
    tour = [(-h[a], -h[b] + r), (-h[a] + r, -h[b]), (h[a] - r, -h[b]), (h[a], -h[b] + r),
            (h[a], h[b] - r), (h[a] - r, h[b]), (-h[a] + r, h[b]), (-h[a], h[b] - r)]
    if (axe, a, b) in ((0, 1, 2), (2, 0, 1)):
        pass
    else:
        tour = tour[::-1]
    v = []
    for t in np.linspace(-h[axe], h[axe], coupes + 1):
        for x, y in tour:
            p = [0.0, 0.0, 0.0]
            p[axe], p[a], p[b] = t, x, y
            v.append(p)
    v = np.array(v, "f")
    v += np.stack([bruit(v * 3.0 + graine * 7.7 + k * 11.0) for k in range(3)], -1) * usure
    n = len(tour)
    f = [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(coupes) for j in range(n)]
    return v, f + [tuple(range(n))[::-1], tuple(coupes * n + j for j in range(n))]


def tourne(profil, segments):
    """Un profil [(rayon, z)…] tourné autour de z."""
    a = np.linspace(0, 2 * math.pi, segments, endpoint=False)
    v = np.array([(math.cos(t) * r, math.sin(t) * r, z) for r, z in profil for t in a], "f")
    f = [(i * segments + j, i * segments + (j + 1) % segments, (i + 1) * segments + (j + 1) % segments, (i + 1) * segments + j)
         for i in range(len(profil) - 1) for j in range(segments)]
    return v, f


def pont():
    t = Tas()
    hasard = np.random.default_rng(5)

    def haut(x):
        return FLECHE * (1 - (2 * x / LONG) ** 2)

    for i, x in enumerate(np.linspace(-LONG / 2, LONG / 2, int(LONG / 0.27))):
        v, f = poutre_carree((0.255, LARGE + hasard.uniform(-0.1, 0.14), 0.09), 8, 0.012, 0.006, i)
        v = tourner(v, "y", math.degrees(math.atan(8 * FLECHE * x / LONG ** 2)))
        v = tourner(v, "z", hasard.uniform(-0.5, 0.5))
        t.poser(v + [x, hasard.uniform(-0.03, 0.03), haut(x) + hasard.uniform(-0.008, 0.008)], f)
    coupes = np.linspace(-LONG / 2, LONG / 2, 41)

    def longeron(y, z, large, epais):
        v = []
        for x in coupes:
            for dy, dz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                v.append((x, y + dy * large / 2, haut(x) + z + dz * epais / 2))
        f = [(i * 4 + j, i * 4 + (j + 1) % 4, (i + 1) * 4 + (j + 1) % 4, (i + 1) * 4 + j) for i in range(len(coupes) - 1) for j in range(4)]
        t.poser(v, f + [(3, 2, 1, 0), tuple(len(coupes) * 4 - 4 + j for j in range(4))])

    bulbe = [(0.115, 0), (0.12, 0.06), (0.085, 0.09), (0.085, 0.13), (0.125, 0.2), (0.133, 0.25), (0.12, 0.3), (0.08, 0.36), (0.035, 0.41), (0.0, 0.46)]
    for cote in (-1, 1):
        y = cote * (LARGE / 2 - 0.18)
        for z, large, epais in ((-0.25, 0.3, 0.38), (1.12, 0.15, 0.13), (0.62, 0.07, 0.16), (0.2, 0.12, 0.12)):
            longeron(y, z, large, epais)
        for x in np.arange(-LONG / 2 + 0.3, LONG / 2, 2.4):
            v, f = poutre_carree((0.21, 0.21, 1.75), 4, 0.022, 0.008, x)
            t.poser(v + [x, y, haut(x) + 0.6], f)
            v, f = tourne(bulbe, 16)
            t.poser(v + [x, y, haut(x) + 1.47], f, 1.0)
    for x in np.arange(-12.6, 13, 4.2):
        for cote in (-1, 0, 1):
            v, f = tourne([(0.21, -4), (0.205, -2), (0.2, 0), (0.19, haut(x) - 0.3)], 12)
            t.poser(v + [x, cote * 1.9, 0], f)
        v, f = poutre_carree((0.26, 4.9, 0.3), 5, 0.03, 0.01, x)
        t.poser(v + [x, 0, haut(x) - 0.55], f)
    return t


def sabre(courbe, lame, manche, large, coupes=12, leger=False):
    """Une lame plantée : la pointe en bas, à l'origine. « leger » : sans la tresse, pour les centaines du décor."""
    t = Tas()
    s = np.linspace(0, 1, coupes) ** 1.3
    s[1] = 0.03
    axe = courbe * 2 * s * (1 - s)
    w = large * np.minimum(1, (s * 9) ** 0.6) * (0.82 + 0.18 * s)
    e = 0.0068 * np.minimum(1, (s * 14) ** 0.7)
    coupe = np.array([(-1, 0), (-0.35, 0.72), (0.62, 1), (1, 0.55), (1, -0.55), (0.62, -1), (-0.35, -0.72)])
    v = np.concatenate([np.stack([axe + q[0] * w / 2, q[1] * e / 2, s * lame], -1)[:, None] for q in coupe], 1).reshape(-1, 3)
    k = len(coupe)
    t.poser(v, [(i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j) for i in range(coupes - 1) for j in range(k)], 1.0)
    v, f = tourne([(0.006, -0.004), (0.036, -0.004), (0.039, 0), (0.036, 0.004), (0.006, 0.004)], 10 if leger else 20)
    t.poser(v * [1, 0.92, 1] + [0, 0, lame], f, 0.55)
    # La tresse du manche : des losanges en relief.
    hauteurs = np.linspace(0, manche, 5 if leger else max(4, int(manche / 0.0125)))
    v, f = tourne([(0.0162, h) for h in hauteurs] + [(0.012, manche + 0.012), (0.0, manche + 0.013)], 7 if leger else 12)
    h = v[:, 2]
    tour = np.arctan2(v[:, 1], v[:, 0]) / math.pi
    tresse = np.maximum(np.abs((tour + h * 21) % 1 - 0.5), np.abs((tour - h * 21) % 1 - 0.5))
    corps = (h > 0.02) & (h < manche * 0.94)
    v[:, :2] *= (1 + np.where(corps & (tresse > (2 if leger else 0.33)), 0.16, 0))[:, None]
    v[:, 1] *= 0.78
    v[:, 0] -= courbe * 0.9 * h
    t.poser(v + [0, 0, lame + 0.004], f, np.where(tresse > 0.33, 0.0, 0.25))
    return t


def naginata():
    t = sabre(0.09, 0.55, 0.02, 0.036)
    v, f = tourne([(0.0155, z) for z in np.linspace(0.56, 2.31, 6)] + [(0.0, 2.315)], 10)
    t.poser(v, f)
    for z in (0.6, 0.7, 2.2):
        v, f = tourne([(0.0165, z), (0.0185, z + 0.004), (0.0185, z + 0.03), (0.0165, z + 0.034)], 14)
        t.poser(v, f, 0.55)
    return t


def sortir(nom, tas, distance):
    """Cuit l'ombre des creux dans les points, puis écrit le modèle."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    points = np.concatenate(tas.points)
    metal = np.concatenate(tas.metal)
    maille = bpy.data.meshes.new(nom)
    maille.from_pydata(points.tolist(), [], tas.faces)
    maille.update()
    objet = bpy.data.objects.new(nom, maille)
    bpy.context.collection.objects.link(objet)
    bpy.context.view_layer.objects.active = objet
    objet.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(48))
    couleur = maille.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    maille.color_attributes.active_color = couleur
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    scene.render.threads_mode = "FIXED"
    scene.render.threads = int(os.environ.get("FILS", 4))
    scene.world = bpy.data.worlds.new("monde")
    scene.world.light_settings.distance = distance
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
    lu = np.empty(len(points) * 4, "f")
    couleur.data.foreach_get("color", lu)
    ombre = 1 - lu.reshape(-1, 4)[:, 0]
    couleur.data.foreach_set("color", np.stack([metal, ombre, 0 * metal, 0 * metal + 1], -1).astype("f").ravel())
    fichier = os.path.join(SORTIE, nom + ".glb")
    bpy.ops.export_scene.gltf(filepath=fichier, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_materials="NONE", export_animations=False)
    maille.calc_loop_triangles()
    print("%-10s %6d triangles, %.2f Mo, ombre %.2f" % (nom, len(maille.loop_triangles), os.path.getsize(fichier) / 1e6, ombre.mean()), flush=True)


os.makedirs(SORTIE, exist_ok=True)
sortir("pont", pont(), 0.7)
sortir("sabre_a", sabre(0.055, 0.74, 0.27, 0.031), 0.02)
sortir("sabre_b", sabre(0.085, 0.86, 0.30, 0.034), 0.02)
sortir("sabre_c", sabre(0.02, 0.62, 0.20, 0.030), 0.02)
sortir("naginata", naginata(), 0.02)
sortir("sabre_a_leger", sabre(0.055, 0.74, 0.27, 0.031, 7, True), 0.02)
sortir("sabre_b_leger", sabre(0.085, 0.86, 0.30, 0.034, 7, True), 0.02)
sortir("sabre_c_leger", sabre(0.02, 0.62, 0.20, 0.030, 7, True), 0.02)
