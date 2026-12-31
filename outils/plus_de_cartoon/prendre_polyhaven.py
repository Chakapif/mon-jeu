"""Un modèle de Poly Haven (.gltf, ses images à côté) devient un .glb prêt pour le jeu.

    python3 outils/plus_de_cartoon/prendre_polyhaven.py <modele.gltf> <sortie.glb> [noeud…] [--cote 512] [--triangles N]
    (module bpy ; ou blender -b -P … -- les mêmes arguments)

Seuls les nœuds nommés restent (tous sans rien) : un gobelet pris dans un lot de trois.
Le bas à 0, le milieu au centre ; images réduites à --cote pixels, un petit objet vu de
près n'a pas besoin de plus ; --triangles : allégé à N triangles au plus, s'il est posé par
dizaines. Matières et repères restent ceux de l'original.
"""
import sys

import bpy
from mathutils import Vector

arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
reglages = {"--cote": 512, "--triangles": 0}
for cle in reglages:
    if cle in arguments:
        i = arguments.index(cle)
        reglages[cle] = int(arguments[i + 1])
        del arguments[i:i + 2]
cote = reglages["--cote"]
depart, arrivee, gardes = arguments[0], arguments[1], arguments[2:]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=depart)
mailles = [o for o in bpy.data.objects if o.type == "MESH"]
if gardes:
    for o in list(mailles):
        if o.name.split(".")[0] not in gardes and (o.parent is None or o.parent.name.split(".")[0] not in gardes):
            bpy.data.objects.remove(o)
    mailles = [o for o in bpy.data.objects if o.type == "MESH"]
total = sum(len(f.vertices) - 2 for o in mailles for f in o.data.polygons)
if reglages["--triangles"] and total > reglages["--triangles"]:
    for o in mailles:
        modif = o.modifiers.new("alleger", "DECIMATE")
        modif.ratio = reglages["--triangles"] / total
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier="alleger")
    print("ALLÉGÉ", total, "->", sum(len(f.vertices) - 2 for o in mailles for f in o.data.polygons), "triangles")
bpy.context.view_layer.update()
points = [o.matrix_world @ Vector(c) for o in mailles for c in o.bound_box]
bas = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
haut = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
decalage = Vector(((bas.x + haut.x) / 2, (bas.y + haut.y) / 2, bas.z))
for o in bpy.data.objects:
    if o.parent is None:
        o.location -= decalage
for image in bpy.data.images:
    if image.size[0] > cote:
        image.scale(cote, max(1, image.size[1] * cote // image.size[0]))
bpy.ops.object.select_all(action="DESELECT")
for o in bpy.data.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=arrivee, export_format="GLB", use_selection=True, export_image_format="JPEG",
                          export_jpeg_quality=88, export_animations=False, export_yup=True)
print("PRIS", arrivee, "taille", tuple(round(t, 3) for t in (haut - bas)), [o.name for o in mailles])
