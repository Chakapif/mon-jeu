"""nature_formes.py <dossier Poly Haven> <dossier des modèles du jeu> <sortie> [nom …] : de nouvelles formes pour nature.gd.

    blender -b --factory-startup -P outils/poseur/nature_formes.py -- /tmp/ph /tmp/base assets/nature

<dossier Poly Haven> : un sous-dossier par modèle (<slug>/<slug>_1k.gltf et ses images), pris par leur interface.
<dossier des modèles du jeu> : les .glb d'aujourd'hui (bloc_a.glb…), pour la taille de la forme qu'on double.
Chaque forme : les morceaux choisis réunis, allégés, mis à la taille de « comme » (étirés à sa boîte, ou à sa
hauteur, ou à sa plus grande mesure), posés comme lui (même fond, même milieu), écrits sans matière ; leur
image et leur relief à côté, en WebP. nature.gd leur donne leur matière (nature.json, « matieres »).
Un gros rocher a aussi sa version légère, « _leger » (vue de loin).
"""
import os
import sys

import bpy
from mathutils import Vector

# nom : (slug, morceaux (None : tous), triangles, mise à la taille, comme, mesure, image, léger)
#   mise à la taille : « boite » étiré à la boîte de « comme » ; « haut » à « mesure » m de haut
#   (0 : la hauteur de « comme ») ; « long » : sa plus grande mesure à « mesure » m.
FORMES = {
	"bloc_d": ("rock_face_02", None, 1000, "boite", "bloc_a", 0.0, 1024, 150),
	"caillou_d": ("namaqualand_boulder_02", None, 260, "boite", "caillou_c", 0.0, 512, 0),
	"souche_b": ("tree_stump_02", None, 600, "long", "souche", 1.5, 512, 0),
	"racines_a": ("root_cluster_01", None, 500, "long", "souche", 2.2, 512, 0),
	"tronc_b": ("dead_tree_trunk_02", None, 300, "long", "tronc_fin", 1.6, 512, 0),
	"branches_a": ("dry_branches_medium_01", [0], 250, "long", "tronc_fin", 1.2, 512, 0),
	"branches_b": ("dry_branches_medium_01", [1], 250, "long", "tronc_fin", 1.2, 512, 0),
	"fougere_a": ("fern_02", [0], 500, "haut", "buisson_nu", 0.7, 512, 0),
	"fougere_b": ("fern_02", [1], 500, "haut", "buisson_nu", 0.6, 512, 0),
	"fougere_c": ("fern_02", [2], 500, "haut", "buisson_nu", 0.8, 512, 0),
	"ortie_a": ("nettle_plant", [0], 500, "haut", "buisson_nu", 0.7, 512, 0),
	"ortie_b": ("nettle_plant", [3], 500, "haut", "buisson_nu", 0.6, 512, 0),
	"herbe_folle_a": ("weed_plant_02", [0], 400, "haut", "buisson_nu", 0.6, 512, 0),
}


def image_de(nom):
	"""Les formes tirées d'un même modèle partagent son image : « fougere_a » et « fougere_b » -> « fougere »."""
	slug = FORMES[nom][0]
	soeurs = [n for n in FORMES if FORMES[n][0] == slug]
	return nom.rsplit("_", 1)[0] if len(soeurs) > 1 else nom


def triangles(o):
	return sum(len(p.vertices) - 2 for p in o.data.polygons)


def boite_de(chemin):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=chemin)
	cs = [o.matrix_world @ Vector(c) for o in bpy.context.scene.objects if o.type == "MESH" for c in o.bound_box]
	return Vector([min(c[i] for c in cs) for i in range(3)]), Vector([max(c[i] for c in cs) for i in range(3)])


def image_webp(chemin, sortie, cote):
	im = bpy.data.images.load(chemin)
	if im.size[0] > cote:
		im.scale(cote, cote)
	im.file_format = "WEBP"
	sc = bpy.context.scene
	sc.render.image_settings.file_format = "WEBP"
	sc.render.image_settings.quality = 88
	im.save_render(sortie, scene=sc)


def preparer(ph, base, sortie, nom):
	slug, morceaux, voulus, mode, comme, mesure, cote, leger = FORMES[nom]
	bas_c, haut_c = boite_de(os.path.join(base, comme + ".glb"))
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=os.path.join(ph, slug, slug + "_1k.gltf"))
	mailles = sorted([o for o in bpy.context.scene.objects if o.type == "MESH"], key=lambda o: o.name)
	if morceaux is not None:
		mailles = [mailles[i] for i in morceaux]
	for o in list(bpy.context.scene.objects):
		if o not in mailles:
			bpy.data.objects.remove(o)
	for o in mailles:
		m = o.matrix_world.copy()
		o.parent = None
		o.data.transform(m)
		o.matrix_world.identity()
	bpy.ops.object.select_all(action="DESELECT")
	for o in mailles:
		o.select_set(True)
	bpy.context.view_layer.objects.active = mailles[0]
	if len(mailles) > 1:
		bpy.ops.object.join()
	o = bpy.context.view_layer.objects.active
	# Soudé d'abord : les scans sont coupés à chaque couture d'image, l'allègement ouvrirait des fentes.
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.mesh.remove_doubles(threshold=0.0005)
	bpy.ops.object.mode_set(mode="OBJECT")
	avant = triangles(o)
	if avant > voulus:
		d = o.modifiers.new("alleger", "DECIMATE")
		d.ratio = voulus / avant
		bpy.ops.object.modifier_apply(modifier="alleger")
	cs = [Vector(v.co) for v in o.data.vertices]
	lo = Vector([min(c[i] for c in cs) for i in range(3)])
	hi = Vector([max(c[i] for c in cs) for i in range(3)])
	taille, cible = hi - lo, haut_c - bas_c
	if mode == "boite":
		s = Vector([cible[i] / max(taille[i], 1e-4) for i in range(3)])
	elif mode == "haut":
		k = (mesure or cible.z) / max(taille.z, 1e-4)
		s = Vector((k, k, k))
	else:
		k = mesure / max(max(taille), 1e-4)
		s = Vector((k, k, k))
	# Même milieu que la forme qu'il double ; étiré à sa boîte, même fond (sous terre pour un rocher) ;
	# sinon, enfoncé d'au plus 20 cm (une plante pousse au ras du sol).
	milieu = (lo + hi) / 2
	fond = bas_c.z if mode == "boite" else max(bas_c.z, -0.2 if comme in ("souche", "tronc_fin") else -0.03)
	vers = Vector(((bas_c.x + haut_c.x) / 2, (bas_c.y + haut_c.y) / 2, fond))
	for v in o.data.vertices:
		p = v.co - Vector((milieu.x, milieu.y, lo.z))
		v.co = Vector((p.x * s.x, p.y * s.y, p.z * s.z)) + vers
	o.data.update()
	o.name = nom
	o.data.name = nom
	o.data.materials.clear()

	def ecrire(fichier):
		bpy.ops.object.select_all(action="DESELECT")
		o.select_set(True)
		bpy.ops.export_scene.gltf(filepath=fichier, export_format="GLB", use_selection=True,
			export_materials="NONE", export_yup=True, export_apply=True)

	ecrire(os.path.join(sortie, nom + ".glb"))
	t = triangles(o)
	if leger:
		d = o.modifiers.new("alleger", "DECIMATE")
		d.ratio = leger / t
		bpy.ops.object.modifier_apply(modifier="alleger")
		ecrire(os.path.join(sortie, nom + "_leger.glb"))
	tex = os.path.join(ph, slug, "textures")
	image = image_de(nom)
	image_webp(os.path.join(tex, "%s_diff_1k.jpg" % slug), os.path.join(sortie, image + ".webp"), cote)
	image_webp(os.path.join(tex, "%s_nor_gl_1k.jpg" % slug), os.path.join(sortie, image + "_relief.webp"), cote)
	print("FORME %s : %s, %d -> %d triangles%s, %.2f x %.2f x %.2f m" % (nom, slug, avant, t,
		" (léger %d)" % triangles(o) if leger else "", taille.x * s.x, taille.y * s.y, taille.z * s.z))


def main():
	a = sys.argv[sys.argv.index("--") + 1:]
	ph, base, sortie = a[0], a[1], a[2]
	os.makedirs(sortie, exist_ok=True)
	for nom in a[3:] or list(FORMES):
		preparer(ph, base, sortie, nom)


main()
