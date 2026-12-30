"""village_q3.py <dossier des prises> <dossier de sortie> : les objets du village vide (quête 3), allégés.

    blender -b --factory-startup -P outils/poseur/village_q3.py -- <prises> assets/lieux/village_vide

<prises> : le dossier des modèles trouvés par la recherche (darkmod/atelier, polyhaven, ambientcg).
Chaque objet devient un seul .glb : maillages réunis, transformations appliquées, allégé jusqu'à
« triangles », images ramenées à « cote » pixels au plus, posé au sol (y = 0), centré en x et z.
« hauteur » : mis à cette hauteur en mètres (0 : sa taille d'origine). Sources et licences :
assets/lieux/village_vide/SOURCES.md.
"""
import os
import sys

import bpy
from mathutils import Vector

# nom : fichier dans <prises>, triangles au plus, côté des images, hauteur voulue (0 : garder)
OBJETS = {
	"table": ("darkmod/atelier/table_taverne.glb", 600, 1024, 0.0),
	"porte": ("darkmod/atelier/vieille_porte.glb", 1300, 1024, 1.9),
	"tabouret": ("polyhaven/wooden_stool_01/wooden_stool_01_1k.gltf", 1800, 1024, 0.0),
	"assiette": ("polyhaven/carved_wooden_plate/carved_wooden_plate_1k.gltf", 500, 512, 0.0),
	"ecuelle": ("polyhaven/wooden_bowl_02/wooden_bowl_02_1k.gltf", 600, 512, 0.0),
	"pain": ("ambientcg/3DBread006/pain_boule.glb", 500, 512, 0.0),
	"miche": ("ambientcg/3DBread003/pain_miche.glb", 500, 512, 0.0),
	"bougeoir": ("polyhaven/wooden_candlestick/bougeoir_3k.glb", 1500, 512, 0.0),
}


def triangles(objets):
	return sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objets)


def preparer(prises, sortie, nom):
	fichier, voulus, cote, hauteur = OBJETS[nom]
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=os.path.join(prises, fichier))
	mailles = [o for o in bpy.context.scene.objects if o.type == "MESH"]
	for o in bpy.context.scene.objects:
		o.select_set(o in mailles)
	bpy.context.view_layer.objects.active = mailles[0]
	# Les parents (nœuds vides) se défont avant de réunir, pour garder leur place.
	bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	if len(mailles) > 1:
		bpy.ops.object.join()
	objet = bpy.context.view_layer.objects.active
	for o in list(bpy.context.scene.objects):
		if o != objet:
			bpy.data.objects.remove(o)
	avant = triangles([objet])
	if avant > voulus:
		reduire = objet.modifiers.new("alleger", "DECIMATE")
		reduire.ratio = voulus / avant
		bpy.ops.object.modifier_apply(modifier="alleger")
	# Au sol, centré ; Blender a z en haut, Godot y.
	coins = [objet.matrix_world @ Vector(c) for c in objet.bound_box]
	bas = Vector((min(c.x for c in coins), min(c.y for c in coins), min(c.z for c in coins)))
	haut = Vector((max(c.x for c in coins), max(c.y for c in coins), max(c.z for c in coins)))
	echelle = hauteur / (haut.z - bas.z) if hauteur > 0.0 else 1.0
	milieu = Vector(((bas.x + haut.x) / 2.0, (bas.y + haut.y) / 2.0, bas.z))
	for v in objet.data.vertices:
		v.co = (v.co - milieu) * echelle
	objet.name = nom
	objet.data.name = nom
	for image in bpy.data.images:
		if image.size[0] > cote or image.size[1] > cote:
			image.scale(min(cote, image.size[0]), min(cote, image.size[1]))
	taille = (haut - bas) * echelle
	chemin = os.path.join(sortie, nom + ".glb")
	bpy.ops.export_scene.gltf(filepath=chemin, export_format="GLB", export_image_format="JPEG",
		export_yup=True, export_apply=True)
	print("OBJET %s : %d -> %d triangles, %.3f x %.3f x %.3f m (x, profondeur, hauteur), %s" % (
		nom, avant, triangles([objet]), taille.x, taille.y, taille.z, chemin))


def main():
	a = sys.argv[sys.argv.index("--") + 1:]
	prises, sortie = a[0], a[1]
	noms = a[2:] or list(OBJETS)
	os.makedirs(sortie, exist_ok=True)
	for nom in noms:
		preparer(prises, sortie, nom)


main()
