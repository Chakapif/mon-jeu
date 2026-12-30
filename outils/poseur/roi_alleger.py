"""roi_alleger.py : le vieux roi (« Ancient Germanic Warrior King », Pigcraft) allégé, debout, face à +Z du jeu.

    blender -b --factory-startup -P outils/poseur/roi_alleger.py -- scene.gltf sortie.glb [triangles 38000] [hauteur 1.9]

scene.gltf : l'original de Sketchfab (le .zip de la banque, ouvert dans un dossier vide). Les 14 morceaux sont
réunis et soudés (ce n'est qu'un découpage technique), le tout allégé, tourné (il regardait +X), mis à
« hauteur » mètres, les pieds à 0. Images : couleur et relief en 2048, métal et rugosité en 1024.
Puis : outils/benkei/ossature.py avec outils/poseur/mesures_roi.json, et outils/poseur/roi_gestes.py.
"""
import math
import sys

import bpy
import numpy as np

a = sys.argv[sys.argv.index("--") + 1:]
entree, sortie = a[0], a[1]
voulus = int(a[2]) if len(a) > 2 else 38000
hauteur = float(a[3]) if len(a) > 3 else 1.9
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=entree)
mailles = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in mailles:
	m = o.matrix_world.copy()
	o.parent = None
	o.data.transform(m)
	o.matrix_world.identity()
for o in list(bpy.context.scene.objects):
	if o not in mailles:
		bpy.data.objects.remove(o)
bpy.ops.object.select_all(action="DESELECT")
for o in mailles:
	o.select_set(True)
bpy.context.view_layer.objects.active = mailles[0]
bpy.ops.object.join()
roi = bpy.context.view_layer.objects.active
roi.name = "roi"
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.0002)
bpy.ops.object.mode_set(mode="OBJECT")
avant = sum(len(p.vertices) - 2 for p in roi.data.polygons)
dec = roi.modifiers.new("alleger", "DECIMATE")
dec.ratio = voulus / avant
bpy.ops.object.modifier_apply(modifier="alleger")
# Il regardait +X (Blender) ; le jeu veut +Z de Godot, c'est -Y de Blender.
V = np.array([v.co for v in roi.data.vertices])
c, s = math.cos(-math.pi / 2), math.sin(-math.pi / 2)
V = V @ np.array([[c, s, 0], [-s, c, 0], [0, 0, 1]])
lo, hi = V.min(0), V.max(0)
V = (V - np.array([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]])) * (hauteur / (hi[2] - lo[2]))
roi.data.vertices.foreach_set("co", V.astype("f").ravel())
roi.data.update()
for image in bpy.data.images:
	cote = 1024 if "metallic" in image.name.lower() else 2048
	if image.size[0] > cote:
		image.scale(cote, cote)
print("ROI %d -> %d triangles, %.2f m" % (avant, sum(len(p.vertices) - 2 for p in roi.data.polygons), hauteur))
bpy.ops.export_scene.gltf(filepath=sortie, export_format="GLB", export_image_format="JPEG")
