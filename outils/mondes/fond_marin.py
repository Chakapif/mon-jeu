"""fond_marin.py <dossier des rocs> <sortie.glb> : le fond de la boule d'eau, un temple noyé.

À lancer avec Blender 4.5 (module bpy), puis gltfpack -si 0.6 -kn -noq. Une cuvette de roche épouse le bas de la boule (rayon 75 m), hors de
portée du joueur ; des rocs scannés (Poly Haven, CC0) en crèvent la vase, et les colonnes d'un temple géant
s'y dressent encore. Rien ne monte jusqu'aux courants. Rouge des sommets : ombre des creux.
"""
import glob, math, os, random, sys
import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

ROCS, SORTIE = sys.argv[-2], sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.threads_mode, bpy.context.scene.render.threads = 'FIXED', 2
alea = random.Random(31)


def objet(nom, points, faces):
    m = bpy.data.meshes.new(nom)
    m.from_pydata([tuple(p) for p in points], [], [tuple(f) for f in faces])
    m.update()
    o = bpy.data.objects.new(nom, m)
    bpy.context.collection.objects.link(o)
    return o


def seul(o):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def modifier(o, sorte, **reglages):
    seul(o)
    m = o.modifiers.new(sorte, sorte)
    for cle, valeur in reglages.items():
        setattr(m, cle, valeur)
    bpy.ops.object.modifier_apply(modifier=m.name)


def bruit(p, octaves=5):
    return noise.fractal(Vector(p), 1.0, 2.0, octaves)


def crete(p, octaves=4):
    v, f, s = 0.0, 0.5, 1.0
    for _ in range(octaves):
        v += f * (1 - abs(noise.noise(Vector(p) * s))) ** 2
        f, s = f * 0.5, s * 2.1
    return v


def ombrer(o, portee, rayons=36):
    m = o.data
    arbre = BVHTree.FromPolygons([v.co for v in m.vertices], [p.vertices for p in m.polygons])
    h, sens = random.Random(1), []
    while len(sens) < rayons:
        d = Vector([h.uniform(-1, 1) for _ in range(3)])
        if 0.1 < d.length < 1:
            sens.append(d.normalized())
    m.color_attributes.new('Color', 'BYTE_COLOR', 'POINT')
    c = m.color_attributes['Color']
    for v in m.vertices:
        libre = total = 0.0
        for d in sens:
            k = d.dot(v.normal)
            if k < 0:
                d, k = -d, -k
            k *= 1 + 0.8 * d.z  # le jour vient d'en haut
            total += k
            t = arbre.ray_cast(v.co + v.normal * 0.05, d, portee)
            libre += k * (1.0 if t[0] is None else 0.5 * min(t[3] / portee, 1))
        a = (libre / total) ** 1.3 if total else 1.0
        c.data[v.index].color_srgb = (a, 1, 1, 1)


# La cuvette : de l'aplomb jusqu'à 63 degrés, bord déchiqueté.
A, T = 200, 84
points, faces = [], []
for j in range(T + 1):
    for i in range(A):
        phi = 2 * math.pi * i / A
        limite = math.radians(56 + 9 * bruit((math.cos(phi) * 1.6, math.sin(phi) * 1.6, 4), 4))
        th = limite * j / T
        d = Vector((math.sin(th) * math.cos(phi), math.sin(th) * math.sin(phi), -math.cos(th)))
        q = d * 5.0
        monte = 7.5 * max(crete(q * 0.55 + Vector((3, 1, 0))) - 0.42, 0) + 1.6 * bruit(q * 1.3, 5) + 0.35 * bruit(q * 5, 3)
        # Des gradins : la roche casse par bancs.
        monte = monte * 0.6 + 0.4 * (math.floor(monte / 1.6) + min((monte / 1.6 % 1) * 3, 1)) * 1.6
        r = 73.6 - max(monte, -0.5) - 0.8
        if j == T:
            r = 74.4
        points.append(d * r)
for j in range(T):
    for i in range(A):
        a, b = j * A + i, j * A + (i + 1) % A
        faces.append((a, b, b + A, a + A))
fond = objet('Fond', points, faces)
modifier(fond, 'DECIMATE', ratio=0.42)
morceaux = [fond]

# Les rocs scannés, à demi pris dans la vase.
sources = []
for f in sorted(glob.glob(ROCS + '/*.npz')):
    d = np.load(f)
    p = d['p'] - (d['p'].min(0) + d['p'].max(0)) / 2
    roc = objet('roc', p[:, [0, 2, 1]] * [1, -1, 1] / np.linalg.norm(p, axis=1).max(), d['f'])
    if len(d['f']) > 260:
        modifier(roc, 'DECIMATE', ratio=260 / len(d['f']))
    sources.append(roc.data.copy())
    bpy.data.objects.remove(roc)
for k in range(44):
    phi, th = k * 2.399, math.radians(58) * math.sqrt((k + 0.5) / 44)
    d = Vector((math.sin(th) * math.cos(phi), math.sin(th) * math.sin(phi), -math.cos(th)))
    taille = alea.choice((1.6, 2.4, 3.4, 5.5)) * alea.uniform(0.8, 1.3)
    roc = bpy.data.objects.new('roc', alea.choice(sources).copy())
    bpy.context.collection.objects.link(roc)
    roc.data.transform(Matrix.Translation(d * (71.5 - taille * 0.15)) @ Matrix.Rotation(alea.uniform(0, 6.3), 4, 'Z')
                       @ Matrix.Rotation(alea.uniform(-0.5, 0.5), 4, 'X') @ Matrix.Scale(taille, 4))
    morceaux.append(roc)


# Le temple : de hauts fûts à cannelures, d'un seul tenant pour l'œil. Les joints se devinent, le sel a mangé
# la pierre par plaques, et chacun a cassé de travers à sa hauteur.
CANNES, PAR_CANNE = 16, 4


def fut(bm, place, r, haut, graine, joints=5.4, casse=1.0):
    """Un fût de haut mètres. casse : de combien de mètres la cassure penche en haut."""
    C = CANNES * PAR_CANNE
    h = random.Random(graine)
    hauteurs, z = [], 0.0
    while z < haut:  # deux rangs serrés de part et d'autre de chaque joint, quatre entre deux
        L = min(joints * h.uniform(0.85, 1.15), haut - z)
        hauteurs += [(z + L * t, 0.955 if t in (0.0, 1.0) else 1.0) for t in (0.0, 0.035, 0.27, 0.5, 0.73, 0.965, 1.0)]
        z += max(L, 0.05)
    penche = h.uniform(0, 6.3)
    lignes = []
    for z, joint in hauteurs:
        t = z / haut
        ligne = []
        for i in range(C):
            a = 2 * math.pi * i / C
            creux = abs(math.sin(a * CANNES / 2)) ** 0.8  # arêtes vives, creux ronds
            canne = 0.90 + 0.10 * (1 - creux)
            p = Vector((math.cos(a), math.sin(a), 0)) * r * (1 - 0.13 * t)
            q = Vector((p.x, p.y, z * 0.8))
            ronge = max(bruit(q * 0.33 + Vector((graine * 3.7, 0, 0)), 4) - 0.05, 0)  # où la pierre est mangée, plus de cannelure
            canne = canne * (1 - min(ronge * 2.5, 1)) + 0.90 * min(ronge * 2.5, 1) - 0.34 * ronge
            p *= canne * joint * (1 + 0.035 * bruit(q * 1.4, 3))
            p.z = z
            if casse:
                fin = haut - casse * (0.55 + 0.45 * math.cos(a - penche)) - 1.5 * max(bruit(q * 0.55 + Vector((9, graine, 0)), 4) + 0.1, 0)
                p.z = min(z, fin - 0.02 * (haut - z))
            ligne.append(bm.verts.new(place @ p))
        lignes.append(ligne)
    for bas, dessus in zip(lignes, lignes[1:]):
        for i in range(C):
            bm.faces.new((bas[i], bas[(i + 1) % C], dessus[(i + 1) % C], dessus[i]))
    centre = bm.verts.new(place @ Vector((0, 0, haut - casse * 0.9)))
    for i in range(C):
        bm.faces.new((lignes[-1][i], lignes[-1][(i + 1) % C], centre))
    bm.faces.new(lignes[0][::-1])


def bloc(bm, place, x, y, z, graine):
    """Un linteau taillé, aux arêtes mangées."""
    b = bmesh.new()
    bmesh.ops.create_cube(b, size=1.0)
    bmesh.ops.subdivide_edges(b, edges=b.edges[:], cuts=5, use_grid_fill=True)
    points = {}
    for v in b.verts:
        q = v.co * 2
        coin = sum(abs(c) > 0.99 for c in q)
        p = Vector((v.co.x * x, v.co.y * y, v.co.z * z))
        p *= 1 - 0.035 * max(coin - 1, 0) - 0.10 * max(bruit(p * 0.5 + Vector((graine, 0, 0)), 4) - 0.05, 0) * coin
        points[v] = bm.verts.new(place @ (p + Vector((0, 0, 0.12 * bruit(p * 0.8 + Vector((0, graine, 0)), 3)))))
    for f in b.faces:
        bm.faces.new([points[v] for v in f.verts])
    b.free()


bm = bmesh.new()
COLONNES = [(-26, 20, 30, 0.05), (-10, 25, 13, -0.07), (7, 25, 33, 0.03), (24, 21, 8, 0.17),
            (-27, -17, 10, -0.13), (-11, -24, 34, 0.03), (8, -25, 32, -0.02), (25, -19, 26, 0.08)]
for rang, (x, y, haut, penche) in enumerate(COLONNES):
    pied = -math.sqrt(71.0 ** 2 - x * x - y * y) - 1
    base = Matrix.Translation((x, y, pied)) @ Matrix.Rotation(penche, 4, 'X') @ Matrix.Rotation(penche * 0.6, 4, 'Y')
    fut(bm, base, 3.1, haut, rang + 1, casse=0.0 if rang in (5, 6) else alea.uniform(1.5, 4.5))
    bloc(bm, base @ Matrix.Translation((0, 0, 0.3)), 8.2, 8.2, 2.2, rang + 20)
    # Un tronçon tombé à côté, à demi pris dans la vase.
    a = alea.uniform(0, 6.3)
    tx, ty = x + math.cos(a) * 9, y + math.sin(a) * 9
    tz = -math.sqrt(max(71.0 ** 2 - tx * tx - ty * ty, 1)) + 0.9
    if rang % 2 == 0:
        fut(bm, Matrix.Translation((tx, ty, tz)) @ Matrix.Rotation(alea.uniform(0, 6), 4, 'Z') @ Matrix.Rotation(math.pi / 2 + alea.uniform(-0.2, 0.2), 4, 'X'),
            2.9, alea.uniform(7, 12), rang + 50, casse=2.0)
    else:
        bloc(bm, Matrix.Translation((tx, ty, tz)) @ Matrix.Rotation(alea.uniform(0, 6), 4, 'Z') @ Matrix.Rotation(alea.uniform(0.2, 0.7), 4, 'X'), 10, 3.4, 3.2, rang + 70)
# Deux colonnes portent encore leur linteau : on comprend que c'était un temple.
hauts = []
for rang in (5, 6):
    x, y, haut, penche = COLONNES[rang]
    base = Matrix.Translation((x, y, -math.sqrt(71.0 ** 2 - x * x - y * y) - 1)) @ Matrix.Rotation(penche, 4, 'X') @ Matrix.Rotation(penche * 0.6, 4, 'Y')
    bloc(bm, base @ Matrix.Translation((0, 0, haut + 0.7)), 7.6, 7.6, 1.9, rang + 40)
    hauts.append(base @ Vector((0, 0, haut + 3.4)))
sens = hauts[1] - hauts[0]
bloc(bm, Matrix.Translation((hauts[0] + hauts[1]) / 2) @ sens.to_track_quat('X', 'Z').to_matrix().to_4x4(), sens.length + 7.5, 5.2, 3.6, 90)
m = bpy.data.meshes.new('Temple')
bm.to_mesh(m)
bm.free()
temple = bpy.data.objects.new('Temple', m)
bpy.context.collection.objects.link(temple)
morceaux.append(temple)

seul(fond)
for m in morceaux:
    m.select_set(True)
bpy.ops.object.join()
modifier(fond, 'TRIANGULATE')
seul(fond)
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(42))
ombrer(fond, 11.0)
print('Fond', len(fond.data.polygons), 'triangles')
fond.data.materials.clear()
seul(fond)
bpy.ops.export_scene.gltf(filepath=SORTIE, export_format='GLB', use_selection=True, export_yup=True, export_texcoords=False,
                          export_materials='NONE', export_vertex_color='ACTIVE', export_all_vertex_colors=True)
print(SORTIE, os.path.getsize(SORTIE) // 1024, 'Ko')
