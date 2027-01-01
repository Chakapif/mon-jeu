"""atelier.py : monte Talos en pièces rigides sur un squelette, à partir du bloc allégé. Une bibliothèque, pas une commande.

monter(leger.glb) coupe le bloc là où la machine s'articule (pieces.py), bouche chaque coupe d'un couvercle plat,
pose une rotule sombre à chaque articulation pour qu'aucun jour ne s'ouvre quand une pièce tourne, puis attache
chaque pièce, entière, à un seul os : rien ne se tord. Le tout redevient un seul maillage, avec un squelette.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import commun  # noqa: E402
import pieces  # noqa: E402

## Le coin de l'image gardé pour la matière des articulations (alleger.py, PART_DEPLIEE).
UV_SOMBRE = (0.985, 0.985)
SUR_LE_PLAN_M = 2e-4


def _dans(boite, co):
	return boite[0] <= co.x <= boite[1] and boite[2] <= co.z <= boite[3]


def _couper(bm):
	for _nom, point, normale, boite in pieces.coupes():
		faces = [f for f in bm.faces if any(_dans(boite, v.co) for v in f.verts)]
		geom = set(faces)
		for f in faces:
			geom.update(f.edges)
			geom.update(f.verts)
		bmesh.ops.bisect_plane(bm, geom=list(geom), dist=1e-5, plane_co=Vector(point), plane_no=Vector(normale).normalized())
	bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])


def _boucher(bm, nom, uv, couvercle):
	"""Ferme les coupes de la pièce [nom]. Rend {coupe: (milieu, aire)}."""
	mesures = {}
	for coupe, point, normale, boite in pieces.coupes():
		point = Vector(point)
		normale = Vector(normale).normalized()
		bords = [e for e in bm.edges if len(e.link_faces) == 1
			and all(abs((v.co - point).dot(normale)) < SUR_LE_PLAN_M and _dans(boite, v.co) for v in e.verts)]
		if len(bords) < 3:
			continue
		# La pièce est-elle du côté de la normale (l'enfant) ou de l'autre (le parent) ?
		voisin = bords[0].link_faces[0].calc_center_median()
		dehors = -normale if (voisin - point).dot(normale) > 0.0 else normale
		faites = [g for g in bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=False, edges=bords, normal=dehors)["geom"]
			if isinstance(g, bmesh.types.BMFace)]
		aire = 0.0
		milieu = Vector()
		for f in faites:
			if f.normal.dot(dehors) < 0.0:
				f.normal_flip()
			f.smooth = False
			f[couvercle] = 1
			for boucle in f.loops:
				boucle[uv].uv = UV_SOMBRE
			a = f.calc_area()
			aire += a
			milieu += f.calc_center_median() * a
		if aire > 0.0:
			mesures[coupe] = (milieu / aire, aire)
	return mesures


def _rotule(bm, centre, rayon, uv, couvercle):
	avant = set(bm.faces)
	bmesh.ops.create_icosphere(bm, subdivisions=2, radius=rayon, matrix=Matrix.Translation(centre))
	for f in bm.faces:
		if f not in avant:
			f.smooth = True
			f[couvercle] = 1
			for boucle in f.loops:
				boucle[uv].uv = UV_SOMBRE


def monter(fichier_leger):
	"""Rend (maillage, squelette, pivots) : un seul objet, un groupe de sommets par os, rien d'autre dans la scène."""
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=fichier_leger)
	bloc = next(o for o in bpy.context.scene.objects if o.type == "MESH")
	monde = bloc.matrix_world.copy()
	bloc.parent = None
	bloc.data.transform(monde)
	bloc.matrix_world = Matrix()
	for o in list(bpy.context.scene.objects):
		if o is not bloc:
			bpy.data.objects.remove(o)
	bas, haut = commun.bornes(bloc)
	commun.dire("bloc allégé : %d triangles, de %s à %s" % (len(bloc.data.polygons), [round(x, 2) for x in bas], [round(x, 2) for x in haut]))

	# Les normales sont celles d'un maillage lisse, comme à la recuisson : celles du fichier ne suivraient pas les coupes.
	if "custom_normal" in bloc.data.attributes:
		bloc.data.attributes.remove(bloc.data.attributes["custom_normal"])
	bm = bmesh.new()
	bm.from_mesh(bloc.data)
	# Le fichier sépare les sommets à chaque bord du dépliage : on les ressoude, le dépliage reste sur les faces.
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
	_couper(bm)
	etiquette = bm.faces.layers.int.new("piece")
	for f in bm.faces:
		c = f.calc_center_median()
		f[etiquette] = pieces.NOMS.index(pieces.piece(c.x, c.y, c.z))
	bm.to_mesh(bloc.data)
	bm.free()

	morceaux = {}
	mesures = {}
	for numero, nom in enumerate(pieces.NOMS):
		p = bmesh.new()
		p.from_mesh(bloc.data)
		etiquette = p.faces.layers.int["piece"]
		bmesh.ops.delete(p, geom=[f for f in p.faces if f[etiquette] != numero], context="FACES")
		uv = p.loops.layers.uv.verify()
		couvercle = p.faces.layers.int.new("couvercle")
		mesures[nom] = _boucher(p, nom, uv, couvercle)
		morceaux[nom] = p

	pivots = {}
	for nom, parent in pieces.PARENTS:
		if nom in pieces.PIVOTS:
			pivots[nom] = Vector(pieces.PIVOTS[nom])
		else:
			coupe = pieces.ATTACHES[nom][0]
			if coupe not in mesures[nom]:
				raise SystemExit("la pièce %s n'a pas de coupe « %s » : revoir pieces.py" % (nom, coupe))
			pivots[nom] = mesures[nom][coupe][0].copy()
	# La rotule de chaque articulation tient à la pièce parente.
	for nom, parent in pieces.PARENTS:
		if parent is None:
			continue
		coupe, rayon = pieces.ATTACHES[nom]
		p = morceaux[parent]
		_rotule(p, pivots[nom], rayon, p.loops.layers.uv.verify(), p.faces.layers.int["couvercle"])
		commun.dire("  %-14s pivot %s, coupe de %.2f m², rotule de %.2f m" % (nom, [round(x, 2) for x in pivots[nom]],
			mesures[nom].get(coupe, (None, 0.0))[1], rayon))

	objets = []
	for nom in pieces.NOMS:
		maille = bpy.data.meshes.new(nom)
		morceaux[nom].to_mesh(maille)
		morceaux[nom].free()
		o = bpy.data.objects.new(nom, maille)
		bpy.context.scene.collection.objects.link(o)
		groupe = o.vertex_groups.new(name=nom)
		groupe.add(list(range(len(maille.vertices))), 1.0, "REPLACE")
		objets.append(o)
	bpy.data.objects.remove(bloc)
	bpy.ops.object.select_all(action="DESELECT")
	for o in objets:
		o.select_set(True)
	bpy.context.view_layer.objects.active = objets[0]
	bpy.ops.object.join()
	talos = bpy.context.view_layer.objects.active
	talos.name = "Talos"
	talos.data.name = "Talos"
	# Un second dépliage qui ne sert qu'aux lueurs du jeu : le rang de la pièce, et sa hauteur au repos (0 au sol, 1 au sommet).
	masque = talos.data.uv_layers.new(name="pieces")
	rang = np.array([v.groups[0].group for v in talos.data.vertices], "f")
	haut = commun.sommets(talos)[:, 2] / commun.HAUTEUR_M
	coins = np.empty(len(talos.data.loops), "i")
	talos.data.loops.foreach_get("vertex_index", coins)
	masque.data.foreach_set("uv", np.stack([(rang[coins] + 0.5) / len(pieces.NOMS), np.clip(haut[coins], 0.0, 1.0)], 1).ravel())

	donnees = bpy.data.armatures.new("Squelette")
	squelette = bpy.data.objects.new("Squelette", donnees)
	bpy.context.scene.collection.objects.link(squelette)
	bpy.ops.object.select_all(action="DESELECT")
	squelette.select_set(True)
	bpy.context.view_layer.objects.active = squelette
	bpy.ops.object.mode_set(mode="EDIT")
	for nom, parent in pieces.PARENTS:
		os_ = donnees.edit_bones.new(nom)
		os_.head = pivots[nom]
		os_.tail = pivots[nom] + Vector((0.0, 0.0, 0.6))
		os_.roll = 0.0
		if parent is not None:
			os_.parent = donnees.edit_bones[parent]
	bpy.ops.object.mode_set(mode="OBJECT")
	talos.parent = squelette
	modif = talos.modifiers.new("Squelette", "ARMATURE")
	modif.object = squelette
	commun.dire("monté : %d triangles, %d os" % (len(talos.data.polygons), len(donnees.bones)))
	return talos, squelette, pivots


def de_loin(talos, squelette, voulus):
	"""Une copie plus légère de [talos], sur le même squelette, pour quand il est loin."""
	loin = talos.copy()
	loin.data = talos.data.copy()
	loin.name = "TalosLoin"
	loin.data.name = "TalosLoin"
	bpy.context.scene.collection.objects.link(loin)
	bpy.ops.object.select_all(action="DESELECT")
	loin.select_set(True)
	bpy.context.view_layer.objects.active = loin
	loin.modifiers.clear()
	reduction = loin.modifiers.new("loin", "DECIMATE")
	reduction.ratio = voulus / len(loin.data.polygons)
	reduction.use_collapse_triangulate = True
	bpy.ops.object.modifier_apply(modifier="loin")
	loin.data.validate()
	modif = loin.modifiers.new("Squelette", "ARMATURE")
	modif.object = squelette
	commun.dire("de loin : %d triangles" % len(loin.data.polygons))
	return loin


def habiller(objets, dossier_images):
	"""La matière de Talos, avec les images de [dossier_images] (couleur, relief, orm)."""
	matiere = bpy.data.materials.new("bronze_de_talos")
	matiere.use_nodes = True
	noeuds = matiere.node_tree.nodes
	liens = matiere.node_tree.links
	bsdf = noeuds["Principled BSDF"]

	def image(nom, couleur):
		noeud = noeuds.new("ShaderNodeTexImage")
		noeud.image = bpy.data.images.load(os.path.join(dossier_images, nom))
		noeud.image.colorspace_settings.name = "sRGB" if couleur else "Non-Color"
		return noeud

	couleur = image("couleur.webp", True)
	liens.new(couleur.outputs["Color"], bsdf.inputs["Base Color"])
	orm = image("orm.webp", False)
	separe = noeuds.new("ShaderNodeSeparateColor")
	liens.new(orm.outputs["Color"], separe.inputs[0])
	liens.new(separe.outputs[1], bsdf.inputs["Roughness"])
	liens.new(separe.outputs[2], bsdf.inputs["Metallic"])
	relief = image("relief.webp", False)
	bosse = noeuds.new("ShaderNodeNormalMap")
	liens.new(relief.outputs["Color"], bosse.inputs["Color"])
	liens.new(bosse.outputs[0], bsdf.inputs["Normal"])
	lueur = os.path.join(dossier_images, "lueur.webp")
	if os.path.exists(lueur):
		feu = image("lueur.webp", True)
		liens.new(feu.outputs["Color"], bsdf.inputs["Emission Color"])
		bsdf.inputs["Emission Strength"].default_value = 1.0
	matiere.use_backface_culling = True  # les pièces sont fermées : on n'en dessine pas l'intérieur
	for o in objets:
		o.data.materials.clear()
		o.data.materials.append(matiere)
	return matiere


def exporter(fichier, objets, squelette, gestes=False):
	bpy.ops.object.select_all(action="DESELECT")
	for o in list(objets) + [squelette]:
		o.select_set(True)
	bpy.context.view_layer.objects.active = squelette
	bpy.ops.export_scene.gltf(filepath=fichier, use_selection=True, export_format="GLB", export_image_format="WEBP",
		export_image_quality=90, export_tangents=False, export_yup=True, export_animations=gestes, export_skins=True,
		export_def_bones=False, export_rest_position_armature=True, export_animation_mode="ACTIONS" if gestes else "ACTIONS",
		export_force_sampling=True, export_optimize_animation_size=True, export_anim_single_armature=True)
	commun.dire("ÉCRIT", fichier, "%.2f Mo" % (os.path.getsize(fichier) / 1e6))
