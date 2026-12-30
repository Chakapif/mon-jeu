"""reine_voilee.py <modele.glb> : les deux reines de pierre du bras de mer, d'après un scan.

Source et licence : assets/mondes_modeles/SOURCES.md (« Mourning lady statue », madbert, CC-BY 4.0).
Le socle de dalles du scan est coupé, la figure allégée, ternie en vieille pierre grise, mise à sa
hauteur en mètres, posée sur son point d'origine, le visage vers +z de Godot. La seconde reine est la
même, retournée en miroir par sa scène (scenes/mondes/reine_voilee.tscn).
    python3 outils/mondes/reine_voilee.py ~/modeles/mourning_lady.glb
"""
import os
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

SORTIE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/mondes_modeles/reine_voilee.glb")
SOCLE = 0.072        # part de la hauteur du scan prise par les dalles du socle, coupée
HAUTEUR_M = 15.0     # de la pointe du voile aux pieds
TRIANGLES = 9000
COTE = 1024          # images
COULEUR, CLARTE = 0.35, 0.6  # part de couleur gardée, clarté gardée : le ciment blanc devient pierre grise


def preparer(source):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=source)
	mailles = [o for o in bpy.context.scene.objects if o.type == "MESH"]
	for o in list(bpy.context.scene.objects):
		o.select_set(o in mailles)
	bpy.context.view_layer.objects.active = mailles[0]
	bpy.ops.object.make_single_user(object=True, obdata=True)
	bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
	if len(mailles) > 1:
		bpy.ops.object.join()
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	o = bpy.context.view_layer.objects.active
	coins = np.array([v.co[:] for v in o.data.vertices])
	bas, haut = coins.min(0), coins.max(0)
	coupe = bas[2] + SOCLE * (haut[2] - bas[2])
	b = bmesh.new()
	b.from_mesh(o.data)
	bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=(0, 0, coupe), plane_no=(0, 0, 1), clear_inner=True)
	b.to_mesh(o.data)
	b.free()
	avant = sum(len(p.vertices) - 2 for p in o.data.polygons)
	allege = o.modifiers.new("allege", "DECIMATE")
	allege.ratio = TRIANGLES / avant
	bpy.ops.object.modifier_apply(modifier="allege")
	coins = np.array([v.co[:] for v in o.data.vertices])
	bas, haut = coins.min(0), coins.max(0)
	k = HAUTEUR_M / (haut[2] - bas[2])
	pied = Vector(((bas[0] + haut[0]) / 2, (bas[1] + haut[1]) / 2, bas[2]))
	o.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation(-pied))
	o.data.update()
	for autre in list(bpy.context.scene.objects):
		if autre != o:
			bpy.data.objects.remove(autre)
	o.name = o.data.name = "reine_voilee"
	for image in bpy.data.images:
		if image.size[0] > COTE:
			image.scale(COTE, COTE)
		pixels = np.array(image.pixels[:]).reshape(-1, 4)
		gris = pixels[:, :3] @ np.array([0.3, 0.59, 0.11])
		pixels[:, :3] = (gris[:, None] + (pixels[:, :3] - gris[:, None]) * COULEUR) * CLARTE
		image.pixels[:] = pixels.ravel()
		image.update()
	bpy.ops.export_scene.gltf(filepath=SORTIE, export_format="GLB", use_selection=False, export_image_format="JPEG",
		export_jpeg_quality=85, export_animations=False, export_yup=True)
	taille = (haut - bas) * k
	print("reine", avant, "->", sum(len(p.vertices) - 2 for p in o.data.polygons), "triangles, x %.2f y %.2f z %.2f m," % (taille[0], taille[2], taille[1]),
		os.path.getsize(SORTIE) // 1024, "Ko", flush=True)


if __name__ == "__main__":
	preparer(os.path.expanduser(sys.argv[1]))
