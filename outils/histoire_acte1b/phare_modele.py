# Le phare de la quête 4, d'après « Lighthouse_of_X-FivE » (-X-ScornGames, CC-BY 4.0,
# fait par son auteur avec un outil d'IA) : allégé, coupole ternie, posé au sol, images
# en 2048.
#   blender -b -P outils/histoire_acte1b/phare_modele.py -- <archive.zip> <sortie.glb> [triangles]
import bpy
import os
import sys
import tempfile
import zipfile

import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
archive, sortie = args[0], args[1]
cible = int(args[2]) if len(args) > 2 else 150000

dossier = tempfile.mkdtemp()
zipfile.ZipFile(archive).extractall(dossier)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(dossier, "scene.gltf"))

morceaux = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in morceaux:
    o.select_set(True)
bpy.context.view_layer.objects.active = morceaux[0]
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.join()
phare = bpy.context.view_layer.objects.active
phare.name = "Phare"
for o in list(bpy.context.scene.objects):
    if o != phare:
        bpy.data.objects.remove(o, do_unlink=True)


def triangles(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


avant = triangles(phare)
if avant > cible:
    leger = phare.modifiers.new("allege", "DECIMATE")
    leger.ratio = cible / avant
    leger.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="allege")
apres = triangles(phare)

# Au sol, l'axe de la tour au centre (Blender : z en haut).
points = np.array([v.co[:] for v in phare.data.vertices])
bas, haut = points.min(axis=0), points.max(axis=0)
centre = (bas + haut) / 2.0
for v in phare.data.vertices:
    v.co.x -= centre[0]
    v.co.y -= centre[1]
    v.co.z -= bas[2]

# Les images : 2048, la coupole rouge ternie (moins vive, plus sombre, vers la rouille).
for image in bpy.data.images:
    if image.size[0] == 0:
        continue
    if image.size[0] > 2048:
        image.scale(2048, 2048)
    if "baseColor" in image.name:
        px = np.array(image.pixels[:], dtype=np.float32).reshape(-1, 4)
        r, g, b = px[:, 0], px[:, 1], px[:, 2]
        rouge = np.clip((r - np.maximum(g, b)) / (r + 1e-4) * 2.5 - 0.4, 0.0, 1.0)
        gris = (0.3 * r + 0.59 * g + 0.11 * b)[:, None] * np.array([1.15, 0.9, 0.8], dtype=np.float32) * 0.7
        px[:, :3] = px[:, :3] * (1.0 - 0.75 * rouge[:, None]) + gris * (0.75 * rouge[:, None])
        image.pixels[:] = px.ravel()
        print("coupole : %.1f %% des points ternis" % (100.0 * float((rouge > 0.3).mean())))
    image.pack()

os.makedirs(os.path.dirname(os.path.abspath(sortie)), exist_ok=True)
reglages = dict(filepath=os.path.abspath(sortie), export_format="GLB")
try:
    bpy.ops.export_scene.gltf(**reglages, export_image_format="JPEG", export_jpeg_quality=88)
except TypeError:
    bpy.ops.export_scene.gltf(**reglages, export_image_format="JPEG")
taille = haut - bas
print("PHARE : %d triangles -> %d ; %.2f x %.2f x %.2f (largeur, profondeur, hauteur) ; %s, %.1f Mo" % (
    avant, apres, taille[0], taille[1], taille[2], sortie, os.path.getsize(sortie) / 1e6))
