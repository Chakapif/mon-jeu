"""trone_de_pierre.py <dossier des images> : le trône de pierre de la grande salle, fait ici.

Des blocs de calcaire brut, à peine taillés : une estrade de trois marches, une assise d'un bloc,
deux accoudoirs, un dossier d'une seule dalle au sommet cassé en deux bosses, et deux pierres
levées derrière, la gauche plus haute. Une seule matière, « Rock Boulder Dry » de Poly Haven
(CC0) : <dossier>/rock_boulder_dry_diff_1k.jpg et rock_boulder_dry_nor_gl_1k.jpg.
    python3 outils/chateau_nord/trone_de_pierre.py ~/images
Mètres. Blender : le devant est vers -y (+z de Godot), l'origine au sol, contre le mur du fond.
Les mesures sont reprises dans scenes/chateau_nord/grande_salle.tscn (formes qui arrêtent).
"""
import math
import os
import sys

import bpy
from mathutils import Vector

SORTIE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/chateau_nord/objets/trone_de_pierre.glb")
MARCHE = 0.15  # hauteur d'une marche
ASSISE = 0.58  # l'assise au-dessus de l'estrade : le geste « assis » d'Osric est fait pour elle
# nom : largeur, profondeur, hauteur, centre (x, y, z)
BLOCS = {
	"marche_1": (6.6, 3.0, MARCHE, (0, -1.5, MARCHE * 0.5)),
	"marche_2": (6.3, 2.65, MARCHE, (0, -1.325, MARCHE * 1.5)),
	"marche_3": (5.9, 2.3, MARCHE, (0, -1.15, MARCHE * 2.5)),
	"assise": (1.5, 0.6, ASSISE, (0, -0.85, 3 * MARCHE + ASSISE / 2)),  # peu profonde : ses genoux passent devant
	"accoudoir_g": (0.4, 1.1, 0.85, (-0.95, -1.1, 3 * MARCHE + 0.425)),
	"accoudoir_d": (0.4, 1.1, 0.85, (0.95, -1.1, 3 * MARCHE + 0.425)),
}
# Le dossier : son profil de face (x, z), tiré sur DOSSIER_PROFONDEUR vers l'arrière.
DOSSIER = [(-1.15, 0.45), (1.15, 0.45), (1.15, 4.15), (0.8, 4.45), (0.4, 4.3), (0.0, 3.95),
	(-0.4, 4.3), (-0.8, 4.5), (-1.15, 4.25)]
DOSSIER_Y = (-0.05, -0.55)
# Les pierres levées : largeur, profondeur, hauteur au-dessus de l'estrade, x, tour vers le siège (degrés).
# Celle de droite est plus basse : l'escalier de la salle passe au-dessus.
PIERRES = {"pierre_g": (0.9, 0.7, 4.9, -2.4, 15.0), "pierre_d": (0.85, 0.65, 3.4, 2.4, -15.0)}
BRUT = 0.035   # creux et bosses de la pierre (m)
CUBE_UV = 1.6  # une image pour 1,6 m de pierre


def bloc(nom, largeur, profondeur, hauteur, centre):
	bpy.ops.mesh.primitive_cube_add(size=1, location=centre)
	o = bpy.context.active_object
	o.name = nom
	o.scale = (largeur, profondeur, hauteur)
	bpy.ops.object.transform_apply(scale=True)
	return o


def dossier():
	moitie = len(DOSSIER)
	coins = [(x, DOSSIER_Y[0], z) for x, z in DOSSIER] + [(x, DOSSIER_Y[1], z) for x, z in DOSSIER]
	faces = [list(range(moitie))[::-1], list(range(moitie, 2 * moitie))]
	faces += [[i, (i + 1) % moitie, moitie + (i + 1) % moitie, moitie + i] for i in range(moitie)]
	maillage = bpy.data.meshes.new("dossier")
	maillage.from_pydata(coins, [], faces)
	maillage.update()
	o = bpy.data.objects.new("dossier", maillage)
	bpy.context.scene.collection.objects.link(o)
	bpy.context.view_layer.objects.active = o
	o.select_set(True)
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.mesh.normals_make_consistent(inside=False)
	bpy.ops.object.mode_set(mode="OBJECT")
	return o


def pierre(nom, largeur, profondeur, hauteur, x, tour):
	bpy.ops.mesh.primitive_cube_add(size=1)
	o = bpy.context.active_object
	o.name = nom
	lisse = o.modifiers.new("arrondi", "SUBSURF")
	lisse.levels = 3
	bpy.ops.object.modifier_apply(modifier="arrondi")
	for v in o.data.vertices:  # le haut s'arrondit, le bas reste droit sous l'estrade
		if v.co.z < 0:
			v.co.x, v.co.y = v.co.x * 1.25, v.co.y * 1.25
			v.co.z = -0.5
	o.scale = (largeur, profondeur, hauteur + 0.1)
	o.location = (x, -0.5, 3 * MARCHE + (hauteur + 0.1) / 2 - 0.1)
	o.rotation_euler = (0, 0, math.radians(tour))
	bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
	return o


def brut(o, graine):
	if len(o.data.vertices) < 100:
		coupe = o.modifiers.new("coupe", "SUBSURF")
		coupe.subdivision_type = "SIMPLE"
		coupe.levels = 3
		bpy.context.view_layer.objects.active = o
		bpy.ops.object.modifier_apply(modifier="coupe")
	bruit = bpy.data.textures.new("bruit_" + o.name, "CLOUDS")
	bruit.noise_scale = 0.35
	bruit.noise_depth = 2
	creux = o.modifiers.new("creux", "DISPLACE")
	creux.texture = bruit
	creux.strength = BRUT * 2
	creux.mid_level = 0.5
	creux.texture_coords = "GLOBAL"
	bpy.context.view_layer.objects.active = o
	bpy.ops.object.modifier_apply(modifier="creux")


def matiere(dossier_images):
	m = bpy.data.materials.new("calcaire")
	m.use_nodes = True
	noeuds = m.node_tree.nodes
	bsdf = noeuds["Principled BSDF"]
	couleur = noeuds.new("ShaderNodeTexImage")
	couleur.image = bpy.data.images.load(os.path.join(dossier_images, "rock_boulder_dry_diff_1k.jpg"))
	relief = noeuds.new("ShaderNodeTexImage")
	relief.image = bpy.data.images.load(os.path.join(dossier_images, "rock_boulder_dry_nor_gl_1k.jpg"))
	relief.image.colorspace_settings.name = "Non-Color"
	carte = noeuds.new("ShaderNodeNormalMap")
	m.node_tree.links.new(couleur.outputs["Color"], bsdf.inputs["Base Color"])
	m.node_tree.links.new(relief.outputs["Color"], carte.inputs["Color"])
	m.node_tree.links.new(carte.outputs["Normal"], bsdf.inputs["Normal"])
	bsdf.inputs["Roughness"].default_value = 0.92
	return m


def main():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	tous = [bloc(nom, *mesures) for nom, mesures in BLOCS.items()]
	tous.append(dossier())
	tous += [pierre(nom, *mesures) for nom, mesures in PIERRES.items()]
	m = matiere(os.path.expanduser(sys.argv[1]))
	for i, o in enumerate(tous):
		brut(o, i)
		o.data.materials.clear()
		o.data.materials.append(m)
		bpy.ops.object.select_all(action="DESELECT")
		o.select_set(True)
		bpy.context.view_layer.objects.active = o
		bpy.ops.object.mode_set(mode="EDIT")
		bpy.ops.mesh.select_all(action="SELECT")
		bpy.ops.uv.cube_project(cube_size=CUBE_UV)
		bpy.ops.object.mode_set(mode="OBJECT")
	bpy.ops.object.select_all(action="SELECT")
	bpy.context.view_layer.objects.active = tous[0]
	bpy.ops.object.join()
	o = bpy.context.active_object
	o.name = o.data.name = "trone_de_pierre"
	avant = sum(len(p.vertices) - 2 for p in o.data.polygons)
	if avant > 9000:
		allege = o.modifiers.new("allege", "DECIMATE")
		allege.ratio = 9000 / avant
		bpy.ops.object.modifier_apply(modifier="allege")
	bpy.ops.object.shade_smooth()
	bpy.ops.export_scene.gltf(filepath=SORTIE, export_format="GLB", export_image_format="JPEG",
		export_jpeg_quality=85, export_animations=False, export_yup=True)
	coins = [o.matrix_world @ Vector(c) for c in o.bound_box]
	print("trone_de_pierre", avant, "->", sum(len(p.vertices) - 2 for p in o.data.polygons), "triangles ;",
		"haut %.2f m, large %.2f m ;" % (max(c.z for c in coins), max(c.x for c in coins) * 2),
		os.path.getsize(SORTIE) // 1024, "Ko", flush=True)


if __name__ == "__main__":
	main()
