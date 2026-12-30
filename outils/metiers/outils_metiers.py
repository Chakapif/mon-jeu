"""Le couteau à dépecer et la lame rougie de la forge.

    blender -b -P outils/metiers/outils_metiers.py -- <machete.gltf> <dossier de sortie>

Couteau : la « Machete » de Poly Haven, lame raccourcie. L'origine est au milieu du manche,
la lame vers le haut, comme toutes les armes du jeu. Fer : une ébauche de lame martelée,
à plat, le long de X ; U va du talon (0) à la pointe (1).
"""
import math
import os
import random
import sys

import bmesh
import bpy
import numpy
from mathutils import Matrix, Vector

LONG = 0.33          # m, tout le couteau
LAME = 0.55          # ce qu'on garde de la longueur de la lame
source, sortie = sys.argv[sys.argv.index("--") + 1:][:2]


def exporter(objet, nom):
    bpy.ops.object.select_all(action="DESELECT")
    objet.select_set(True)
    bpy.context.view_layer.objects.active = objet
    bpy.ops.export_scene.gltf(filepath=os.path.join(sortie, nom), use_selection=True, export_animations=False,
                              export_image_format="JPEG", export_yup=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source)
mailles = [o for o in bpy.data.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in mailles:
    o.data.transform(o.matrix_world)
    o.matrix_world = Matrix.Identity(4)
    o.parent = None
    o.select_set(True)
bpy.context.view_layer.objects.active = mailles[0]
if len(mailles) > 1:
    bpy.ops.object.join()
couteau = bpy.context.view_layer.objects.active
p = numpy.array([tuple(s.co) for s in couteau.data.vertices])
print("COUTEAU taille", p.max(0) - p.min(0))
long = int(numpy.argmax(p.max(0) - p.min(0)))
mince = int(numpy.argmin(p.max(0) - p.min(0)))
large = 3 - long - mince
q = numpy.stack([p[:, large], p[:, mince], p[:, long]], 1)
if numpy.linalg.det(numpy.eye(3)[[large, mince, long]]) < 0:
    q[:, 1] *= -1
q -= q.min(0)
total = q[:, 2].max()
# Le manche est le bout le plus épais.
epais = [numpy.ptp(q[(q[:, 2] >= a * total / 20) & (q[:, 2] <= (a + 1) * total / 20), 1]) if ((q[:, 2] >= a * total / 20) & (q[:, 2] <= (a + 1) * total / 20)).any() else 0 for a in range(20)]
print("COUTEAU épaisseur par vingtième", [round(float(e), 4) for e in epais])
if sum(epais[:7]) < sum(epais[13:]):
    q[:, 2] = total - q[:, 2]
    q[:, 0] = q[:, 0].max() - q[:, 0]
    epais.reverse()
garde = next((a for a in range(3, 20) if epais[a] < 0.45 * max(epais[:4])), 7) * total / 20
print("COUTEAU garde à", round(garde / total, 2))
haut = q[:, 2] > garde
q[haut, 2] = garde + (q[haut, 2] - garde) * LAME
echelle = LONG / q[:, 2].max()
q *= echelle
garde *= echelle
manche = q[:, 2] < garde
q -= numpy.array([(q[manche, 0].max() + q[manche, 0].min()) / 2, (q[manche, 1].max() + q[manche, 1].min()) / 2, garde * 0.55])
for s, v in zip(couteau.data.vertices, q):
    s.co = Vector(v)
couteau.data.update()
couteau.name = couteau.data.name = "Couteau"
print("COUTEAU pointe à", round(float(q[:, 2].max()), 3), "m de la main, triangles", sum(len(f.vertices) - 2 for f in couteau.data.polygons))
exporter(couteau, "couteau.glb")

random.seed(4)
bm = bmesh.new()
uv = bm.loops.layers.uv.new("UVMap")
N, FORME = 26, [(-1, 0), (-0.72, 1), (0.72, 1), (1, 0), (0.72, -1), (-0.72, -1)]
anneaux = []
for i in range(N + 1):
    t = i / N
    if t < 0.24:      # la soie, étroite
        l, e = 0.0105, 0.0055
    else:
        u = (t - 0.24) / 0.76
        l = 0.0245 * (1 - max(0.0, u - 0.72) / 0.28) ** 0.8 + 0.0006
        e = 0.0062 * (1 - 0.35 * u)
    creux = random.uniform(-0.0009, 0.0009)
    anneaux.append([bm.verts.new((t * 0.46 - 0.23, y * l + random.uniform(-0.0008, 0.0008) + 0.004 * math.sin(t * 3),
                                  z * e + creux + (0.0062 if z >= 0 else 0.0055))) for y, z in FORME])
for i in range(N):
    for k in range(6):
        f = bm.faces.new((anneaux[i][k], anneaux[i + 1][k], anneaux[i + 1][(k + 1) % 6], anneaux[i][(k + 1) % 6]))
        for boucle, a, b in zip(f.loops, (i, i + 1, i + 1, i), (k, k, k + 1, k + 1)):
            boucle[uv].uv = (a / N, b / 6)
bm.faces.new(anneaux[0])
bm.faces.new(list(reversed(anneaux[N])))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
donnees = bpy.data.meshes.new("FerRouge")
bm.to_mesh(donnees)
fer = bpy.data.objects.new("FerRouge", donnees)
bpy.context.collection.objects.link(fer)
for f in donnees.polygons:
    f.use_smooth = False
exporter(fer, "fer_rouge.glb")
print("FER", len(donnees.polygons), "faces")
