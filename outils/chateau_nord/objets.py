"""objets.py <dossier des modèles> [nom ...] : les objets de la cour, allégés.

Sources et licences : assets/chateau_nord/objets/SOURCES.md. Chaque objet devient un seul
maillage, une seule matière, à sa taille en mètres, posé sur son point d'origine.
    python3 outils/chateau_nord/objets.py ~/modeles_de_la_cour enclume torche
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

SORTIE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/chateau_nord/objets")
# nom : fichier, plus grande mesure (m), triangles au plus, côté des images, point d'origine,
# quarts de tour (le devant est vers +z de Godot), part de couleur gardée, clarté gardée
OBJETS = {
	"enclume": ("f6123f83", 1.15, 2200, 512, "bas", 0, 1.0, 1.0),
	"meule": ("eb2ae5a1", 1.35, 2600, 512, "bas", 0, 1.0, 0.55),
	"soufflet": ("87d4d298", 1.7, 1900, 512, "bas", 0, 1.0, 1.0),
	"brasero": ("cff29e53", 1.3, 1200, 512, "bas", 0, 0.8, 0.55),
	"torche": ("77db436d", 0.95, 1000, 256, "mur", 1, 1.0, 1.0),
	"crane": ("ebd6e5b5", 1.1, 1800, 512, "mur", 0, 0.3, 1.0),
	# Les armes d'Isaure, posées debout ou à plat dans scenes/chateau_nord/etals.tscn.
	"epee": ("armes/antique_estoc", 1.15, 1400, 512, "milieu", 0, 1.0, 1.0),
	"hache": ("armes/wooden_axe", 0.85, 1000, 512, "milieu", 0, 0.5, 0.6),
	"hache_longue": ("armes/wooden_axe_03", 1.05, 1000, 512, "milieu", 0, 0.5, 0.6),
	"dague": ("armes/ornate_medieval_dagger", 0.42, 1000, 512, "milieu", 0, 0.6, 0.75),
	"marteau": ("armes/ornate_war_hammer", 1.15, 1200, 512, "milieu", 0, 0.6, 0.75),
	"ecu": ("armes/kite_shield", 1.05, 1300, 512, "milieu", 0, 0.12, 0.5),  # repeint : voir REPEINTS
	"tete_de_cerf": ("d28946e4", 1.35, 3000, 512, "mur", 0, 0.7, 1.0),
	# Au milieu du fond de la grande salle, sur son estrade (scenes/chateau_nord/grande_salle.tscn).
	"trone": ("simple_scratched_throne", 1.85, 8000, 1024, "bas", 2, 1.0, 0.8),
}

# nom : la couleur du cuir qui remplace la peinture ; les images dont le nom contient « trim » sont du fer.
REPEINTS = {"ecu": (0.21, 0.17, 0.135)}


def preparer(source, nom):
	fichier, mesure, triangles, cote, origine, quarts, couleur, clarte = OBJETS[nom]
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=os.path.join(source, fichier, "modele.glb"))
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
	avant = sum(len(p.vertices) - 2 for p in o.data.polygons)
	if avant > triangles:
		allege = o.modifiers.new("allege", "DECIMATE")
		allege.ratio = triangles / avant
		bpy.ops.object.modifier_apply(modifier="allege")
	o.data.transform(Matrix.Rotation(-math.pi / 2 * quarts, 4, "Z"))
	o.data.update()
	coins = [v.co for v in o.data.vertices]
	bas = Vector([min(c[i] for c in coins) for i in range(3)])
	haut = Vector([max(c[i] for c in coins) for i in range(3)])
	k = mesure / max(haut - bas)
	pied = Vector(((bas.x + haut.x) / 2, (bas.y + haut.y) / 2, bas.z))
	if origine == "mur":  # le dos, à mi-hauteur ; le mur est derrière, vers +y de Blender
		pied = Vector(((bas.x + haut.x) / 2, haut.y, (bas.z + haut.z) / 2))
	elif origine == "milieu":
		pied = (bas + haut) / 2
	o.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation(-pied))
	for autre in list(bpy.context.scene.objects):
		if autre != o:
			bpy.data.objects.remove(autre)
	o.name = o.data.name = nom
	for image in bpy.data.images:
		if image.size[0] > cote:
			image.scale(cote, cote)
		if min(couleur, clarte) < 1 and image.colorspace_settings.name == "sRGB":
			pixels = np.array(image.pixels[:]).reshape(-1, 4)
			gris = pixels[:, :3] @ np.array([0.3, 0.59, 0.11])
			pixels[:, :3] = (gris[:, None] + (pixels[:, :3] - gris[:, None]) * couleur) * clarte
			if nom in REPEINTS and "trim" not in image.name:
				pixels[:, :3] = np.array(REPEINTS[nom]) * (0.7 + 0.3 * gris[:, None])
			image.pixels[:] = pixels.ravel()
			image.update()
	bpy.ops.export_scene.gltf(filepath=os.path.join(SORTIE, nom + ".glb"), export_format="GLB", use_selection=False,
		export_image_format="JPEG", export_jpeg_quality=85, export_animations=False, export_yup=True)
	taille = (haut - bas) * k
	print("objet", nom, avant, "->", sum(len(p.vertices) - 2 for p in o.data.polygons), "triangles,", len(o.data.materials), "matière(s),",
		"x %.2f y %.2f z %.2f" % (taille.x, taille.z, taille.y), os.path.getsize(os.path.join(SORTIE, nom + ".glb")) // 1024, "Ko", flush=True)


if __name__ == "__main__":
	os.makedirs(SORTIE, exist_ok=True)
	for nom in sys.argv[2:] or OBJETS:
		preparer(os.path.expanduser(sys.argv[1]), nom)
