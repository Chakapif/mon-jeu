"""silhouettes.py : les morts de la quête 8 et l'ombre de la sœur, tirés de corps déjà dans le jeu.

    python3 outils/histoire/silhouettes.py [dossier d'images]        (bpy et numpy)

Écrit assets/histoire/ombres/foule.glb (quatre corps figés dans un pas, sans image : leur couleur est
dans leurs points) et soeur.glb (un corps à os, gestes « marche » et « montre »). Chaque corps est posé, débarrassé
de ce qu'il porte, puis simplifié. Modèles et licences : assets/histoire/ombres/SOURCES.md.
"""
import math
import os
import sys

import bpy  # avant bmesh et numpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

RACINE = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
SORTIE = os.path.join(RACINE, "assets/histoire/ombres")
VOULU = 2400                # triangles par corps de la foule
MAINS = ("hand", "index", "middle", "pinky", "ring", "thumb", "wrist")
# modèle ; matières gardées (toutes si vide) ; pas (degrés), tête baissée (degrés), hauteur (m)
FOULE = {
	"capuche": ("heros_realiste/rodeur", ("Heros",), 20, 24, 1.78),
	"robe": ("enchanteresse/melusine", ("Peau", "Robe", "Laine", "Guimpe", "Cheveux"), 11, 20, 1.66),
	"tablier": ("habitants/thibault", ("thibault_opaque", "thibault_tete"), 17, 16, 1.74),
	"fichu": ("habitants/maelle", ("maelle_opaque", "maelle_tete"), 12, 18, 1.62),
	"cape": ("habitants/roland", ("roland_opaque",), 18, 22, 1.84),
}
# Ceux-là sont faits de dizaines de pièces posées l'une sur l'autre : une seule peau d'abord.
UNE_PEAU = ("tablier", "fichu", "cape")


def vider():
	bpy.ops.wm.read_factory_settings(use_empty=True)


def importer(modele):
	"""Le squelette et ses maillages, sans la version « loin »."""
	avant = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=os.path.join(RACINE, "assets", modele + ".glb"))
	neufs = [o for o in bpy.data.objects if o not in avant]
	os_ = next(o for o in neufs if o.type == "ARMATURE")
	corps = []
	for o in neufs:
		if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers) and "_loin" not in o.name and "_lueur" not in o.name:
			corps.append(o)
		elif o.type == "MESH":
			bpy.data.objects.remove(o)
	os_.animation_data_clear()
	return os_, corps


def nom_simple(n):
	return n.lower().replace(".", "_")


def os_de(armature, nom):
	return next((b for b in armature.pose.bones if nom_simple(b.name) == nom), None)


def premier(armature, *noms):
	return next(b for b in (os_de(armature, n) for n in noms) if b is not None)


def tourner(os_pose, axe, degres):
	"""Autour de sa tête, sur un axe du monde."""
	bpy.context.view_layer.update()
	m = os_pose.matrix.copy()
	ici = m.translation.copy()
	r = Matrix.Rotation(math.radians(degres), 4, axe)
	os_pose.matrix = Matrix.Translation(ici) @ r @ Matrix.Translation(-ici) @ m
	bpy.context.view_layer.update()


def viser(os_pose, suivant, vers):
	"""Tourne cet os pour que le suivant soit dans cette direction."""
	bpy.context.view_layer.update()
	m = os_pose.matrix.copy()
	ici = m.translation.copy()
	r = (suivant.matrix.translation - ici).rotation_difference(Vector(vers)).to_matrix().to_4x4()
	os_pose.matrix = Matrix.Translation(ici) @ r @ Matrix.Translation(-ici) @ m
	bpy.context.view_layer.update()


def au_repos(armature):
	for b in armature.pose.bones:
		b.matrix_basis = Matrix.Identity(4)
	bpy.context.view_layer.update()


def bras(armature, cote, haut, bas):
	"""cote : « l » ou « r ». Dans Blender, le corps regarde -Y ; sa gauche est en +X."""
	h = premier(armature, "upperarm_" + cote)
	a = premier(armature, "lowerarm_" + cote)
	m = premier(armature, "hand_" + cote)
	s = 1 if cote == "l" else -1
	viser(h, a, (haut[0] * s, haut[1], haut[2]))
	viser(a, m, (bas[0] * s, bas[1], bas[2]))


def pas(armature, degres, tete):
	"""Un pas, figé : jambe gauche devant, l'autre derrière, les bras qui pendent."""
	for cote, signe in (("l", 1), ("r", -1)):
		tourner(premier(armature, "thigh_" + cote, "upperleg_" + cote), "X", -degres * signe)
		tourner(premier(armature, "calf_" + cote, "lowerleg_" + cote), "X", degres * (.25 if signe > 0 else .9))
	tourner(premier(armature, "spine_02", "chest"), "X", tete * .35)
	tourner(premier(armature, "neck_01"), "X", tete * .35)
	tourner(premier(armature, "head"), "X", tete * .5)
	bras(armature, "l", (.20, .10, -1), (.06, -.10, -1))
	bras(armature, "r", (.20, -.12, -1), (.06, -.32, -1))


def couleur_lineaire(image):
	"""L'image, en lumière réelle, réduite à 512 points de côté au plus."""
	l, h = image.size
	p = np.empty(l * h * 4, np.float32)
	image.pixels.foreach_get(p)
	p = p.reshape(h, l, 4)
	pas_ = max(1, l // 512)
	p = p[::pas_, ::pas_]
	c = p[..., :3]
	return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def image_de(matiere):
	if matiere is None or not matiere.use_nodes:
		return None
	b = next((n for n in matiere.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
	a_voir = [l.from_node for l in b.inputs["Base Color"].links] if b else []
	while a_voir:
		n = a_voir.pop()
		if n.type == "TEX_IMAGE":
			return n.image
		a_voir += [l.from_node for e in n.inputs for l in e.links]
	return None


def sans_ce_qu_il_porte(o, armature, matieres):
	"""Retire les matières non gardées et les morceaux tenus ou portés (arme, lanterne, sac à dos)."""
	groupes = {g.index: nom_simple(g.name) for g in o.vertex_groups}
	b = bmesh.new()
	b.from_mesh(o.data)
	if matieres:
		non = [f for f in b.faces if o.data.materials[f.material_index].name.split(".0")[0] not in matieres]
		bmesh.ops.delete(b, geom=non, context="FACES")
	poids = b.verts.layers.deform.verify()
	b.verts.ensure_lookup_table()
	# Les points d'une couture sont à la même place : les morceaux se comptent places confondues.
	places = {}
	for v in b.verts:
		places.setdefault(tuple(round(x, 4) for x in v.co), []).append(v)
	vus, a_retirer = set(), []
	for depart in b.verts:
		if depart.index in vus:
			continue
		morceau, pile = [], [depart]
		vus.add(depart.index)
		while pile:
			v = pile.pop()
			morceau.append(v)
			for w in [e.other_vert(v) for e in v.link_edges] + places[tuple(round(x, 4) for x in v.co)]:
				if w.index not in vus:
					vus.add(w.index)
					pile.append(w)
		p = np.array([v.co for v in morceau])
		taille = np.ptp(p, axis=0)
		milieu = (p.min(0) + p.max(0)) / 2
		main = np.mean([any(groupes[g].startswith(MAINS) and q > .5 for g, q in v[poids].items()) for v in morceau])
		tenu = main > .6 and taille.max() > .21
		au_dos = milieu[1] > .17 and taille[2] < .75 and p[:, 1].min() > .05
		pendu = taille.max() < .30 and .55 < milieu[2] < 1.25 and abs(milieu[1]) > .11 and main < .1
		if tenu or au_dos or pendu:
			a_retirer += morceau
	bmesh.ops.delete(b, geom=a_retirer, context="VERTS")
	b.to_mesh(o.data)
	b.free()


def peindre(o):
	"""La couleur de chaque point, lue dans l'image de sa matière."""
	me = o.data
	uv = np.empty(len(me.loops) * 2, np.float32)
	me.uv_layers.active.data.foreach_get("uv", uv)
	uv = uv.reshape(-1, 2) % 1
	point = np.empty(len(me.loops), int)
	me.loops.foreach_get("vertex_index", point)
	mat = np.empty(len(me.polygons), int)
	me.polygons.foreach_get("material_index", mat)
	debut = np.empty(len(me.polygons), int)
	me.polygons.foreach_get("loop_total", debut)
	mat = np.repeat(mat, debut)
	couleurs = np.full((len(me.vertices), 4), .25, np.float32)
	couleurs[:, 3] = 1
	for k, m in enumerate(me.materials):
		im = image_de(m)
		ici = mat == k
		if im is None or not ici.any():
			continue
		c = couleur_lineaire(im)
		h, l = c.shape[:2]
		y, x = (uv[ici, 1] * (h - 1)).astype(int), (uv[ici, 0] * (l - 1)).astype(int)
		couleurs[point[ici], :3] = c[y, x]
	for a in list(me.color_attributes):
		me.color_attributes.remove(a)
	me.color_attributes.new("Color", "FLOAT_COLOR", "POINT").data.foreach_set("color", couleurs.ravel())


def figer(objets, nom):
	"""Un seul maillage, dans la pose du moment, sans os."""
	bpy.context.view_layer.update()
	graphe = bpy.context.evaluated_depsgraph_get()
	figes = []
	for o in objets:
		me = bpy.data.meshes.new_from_object(o.evaluated_get(graphe), preserve_all_data_layers=True, depsgraph=graphe)
		me.transform(o.matrix_world)
		f = bpy.data.objects.new(nom, me)
		bpy.context.scene.collection.objects.link(f)
		figes.append(f)
	bpy.ops.object.select_all(action="DESELECT")
	for f in figes:
		f.select_set(True)
	bpy.context.view_layer.objects.active = figes[0]
	bpy.ops.object.join()
	return figes[0]


def nb_triangles(o):
	m = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
	m.calc_loop_triangles()
	return len(m.loop_triangles)


def simplifier(o, voulu):
	s = o.modifiers.new("soude", "WELD")
	s.merge_threshold = .004
	avant = nb_triangles(o)
	d = o.modifiers.new("moins", "DECIMATE")
	d.use_collapse_triangulate = True
	d.ratio = min(1.0, voulu / avant)
	me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()), preserve_all_data_layers=True,
		depsgraph=bpy.context.evaluated_depsgraph_get())
	o.modifiers.clear()
	o.data = me
	me.materials.clear()
	while me.uv_layers:
		me.uv_layers.remove(me.uv_layers[0])
	me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
	me.validate()


def une_seule_peau(o):
	"""Toutes ses pièces fondues en une surface ; chaque point reprend la couleur la plus proche."""
	arbre = KDTree(len(o.data.vertices))
	for v in o.data.vertices:
		arbre.insert(v.co, v.index)
	arbre.balance()
	avant = np.empty(len(o.data.vertices) * 4, np.float32)
	o.data.color_attributes["Color"].data.foreach_get("color", avant)
	avant = avant.reshape(-1, 4)
	e = o.modifiers.new("epais", "SOLIDIFY")
	e.thickness, e.offset = .016, 0
	r = o.modifiers.new("peau", "REMESH")
	r.mode, r.voxel_size = "VOXEL", .009
	l = o.modifiers.new("lisse", "SMOOTH")
	l.factor, l.iterations = .5, 3
	g = bpy.context.evaluated_depsgraph_get()
	me = bpy.data.meshes.new_from_object(o.evaluated_get(g), depsgraph=g)
	o.modifiers.clear()
	o.data = me
	b = bmesh.new()
	b.from_mesh(me)
	restent, retirer, plus_gros = set(b.verts), [], len(b.verts) * .2
	while restent:  # les miettes et le dedans
		pile, morceau = [restent.pop()], []
		while pile:
			v = pile.pop()
			morceau.append(v)
			for a in v.link_edges:
				w = a.other_vert(v)
				if w in restent:
					restent.remove(w)
					pile.append(w)
		if len(morceau) < plus_gros:
			retirer += morceau
	bmesh.ops.delete(b, geom=retirer, context="VERTS")
	b.to_mesh(me)
	b.free()
	couleurs = avant[[arbre.find(v.co)[1] for v in me.vertices]]
	for a in list(me.color_attributes):
		me.color_attributes.remove(a)
	me.color_attributes.new("Color", "FLOAT_COLOR", "POINT").data.foreach_set("color", couleurs.ravel())


def a_la_hauteur(o, hauteur):
	z = np.array([v.co.z for v in o.data.vertices])
	x = np.array([v.co.x for v in o.data.vertices])
	o.data.transform(Matrix.Scale(hauteur / (z.max() - z.min()), 4) @ Matrix.Translation((-float(np.median(x)), 0, -float(z.min()))))


def exporter(nom, objets, gestes=False):
	bpy.ops.object.select_all(action="DESELECT")
	for o in objets:
		o.select_set(True)
	os.makedirs(SORTIE, exist_ok=True)
	bpy.ops.export_scene.gltf(filepath=os.path.join(SORTIE, nom), export_format="GLB", use_selection=True, export_yup=True,
		export_animations=gestes, export_animation_mode="ACTIONS", export_vertex_color="ACTIVE", export_skins=gestes,
		export_image_format="WEBP", export_image_quality=82, export_materials="EXPORT" if gestes else "NONE", export_morph=False,
		export_optimize_animation_size=True)
	print("écrit : %s, %d octets" % (nom, os.path.getsize(os.path.join(SORTIE, nom))))


def la_foule():
	vider()
	faits = []
	for nom, (modele, matieres, degres, tete, hauteur) in FOULE.items():
		armature, corps = importer(modele)
		for o in list(corps):
			sans_ce_qu_il_porte(o, armature, matieres)
			if len(o.data.polygons) == 0:
				corps.remove(o)
				continue
			peindre(o)
		au_repos(armature)
		pas(armature, degres, tete)
		f = figer(corps, nom)
		for o in [x for x in bpy.data.objects if x not in faits and x is not f]:
			bpy.data.objects.remove(o)
		if nom in UNE_PEAU:
			une_seule_peau(f)
		simplifier(f, VOULU)
		a_la_hauteur(f, hauteur)
		f.name = f.data.name = nom
		print("%-8s %d triangles, %d points" % (nom, nb_triangles(f), len(f.data.vertices)))
		faits.append(f)
	exporter("foule.glb", faits)
	return faits


# --- La sœur --------------------------------------------------------------------------

def garder(o, condition):
	"""Ne garde que les faces dont les points vérifient : condition(part de la tête, part des épaules, matière)."""
	tete = {g.index for g in o.vertex_groups if nom_simple(g.name) == "head"}
	epaules = {g.index for g in o.vertex_groups if nom_simple(g.name).startswith(("upperarm", "clavicle"))}
	b = bmesh.new()
	b.from_mesh(o.data)
	poids = b.verts.layers.deform.verify()
	non = [f for f in b.faces if not condition(min(sum(q for g, q in v[poids].items() if g in tete) for v in f.verts),
		max(sum(q for g, q in v[poids].items() if g in epaules) for v in f.verts), o.data.materials[f.material_index].name.split(".0")[0])]
	bmesh.ops.delete(b, geom=non, context="FACES")
	b.to_mesh(o.data)
	b.free()


def cle(armature, image, pose):
	au_repos(armature)
	pose()
	for b in armature.pose.bones:
		b.rotation_mode = "QUATERNION"
		b.keyframe_insert("rotation_quaternion", frame=image)
		b.keyframe_insert("location", frame=image)


def geste(armature, nom, cles):
	action = bpy.data.actions.new(nom)
	armature.animation_data_create()
	armature.animation_data.action = action
	for image, pose in cles:
		cle(armature, image, pose)
	piste = armature.animation_data.nla_tracks.new()
	piste.name = nom
	piste.strips.new(nom, int(cles[0][0]), action)
	armature.animation_data.action = None


def la_soeur():
	"""La robe de laine et les mains d'un corps, le visage d'Isaure : sa sœur lui ressemble."""
	vider()
	armature, corps = importer("enchanteresse/melusine")
	robe = corps[0]
	garder(robe, lambda t, e, m: m in ("Robe", "Cheveux") or (m == "Guimpe" and e < .3) or (m == "Peau" and t < .5))
	elle, morceaux = importer("habitants/isaure")
	tete = next(o for o in morceaux if "tete" in o.name.lower() or any(m and "tete" in m.name for m in o.data.materials))
	ici = armature.matrix_world @ armature.data.bones[premier(armature, "head").name].head_local
	la = elle.matrix_world @ elle.data.bones[premier(elle, "head").name].head_local
	tete.data.transform(robe.matrix_world.inverted() @ Matrix.Translation(ici - la) @ tete.matrix_world)
	print("tête : %s -> %s" % (tuple(round(x, 3) for x in la), tuple(round(x, 3) for x in ici)))
	for m in list(tete.modifiers):
		tete.modifiers.remove(m)
	tete.vertex_groups.clear()
	tete.vertex_groups.new(name=premier(armature, "head").name).add(range(len(tete.data.vertices)), 1.0, "REPLACE")
	tete.parent = robe.parent
	tete.matrix_world = robe.matrix_world
	bpy.ops.object.select_all(action="DESELECT")
	robe.select_set(True)
	tete.select_set(True)
	bpy.context.view_layer.objects.active = robe
	bpy.ops.object.join()
	for o in [x for x in bpy.data.objects if x not in (robe, armature)]:
		bpy.data.objects.remove(o)
	robe.name = robe.data.name = "Soeur"
	for m in robe.data.materials:  # seulement sa couleur : l'ombre n'a besoin de rien d'autre
		n = m.node_tree.nodes.get("Principled BSDF") or next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
		im = image_de(m)
		for e in n.inputs:
			for l in list(e.links):
				if e.name not in ("Base Color", "Alpha"):
					m.node_tree.links.remove(l)
		if im is not None and max(im.size) > 1024:
			im.scale(im.size[0] * 1024 // max(im.size), im.size[1] * 1024 // max(im.size))

	def debout(jambe=0.0, leve=0.0):
		def pose():
			for cote, s in (("l", 1), ("r", -1)):
				tourner(premier(armature, "thigh_" + cote), "X", -jambe * s)
				tourner(premier(armature, "calf_" + cote), "X", max(0.0, -jambe * s) * .9 + 2)
			bras(armature, "l", (.16, .05 + jambe * .008, -1), (.05, -.12, -1))
			a, v = Vector((.16, .05 - jambe * .008, -1)), Vector((.10, -.80, -.62))
			b, w = Vector((.05, -.12, -1)), Vector((.02, -1, -.10))
			bras(armature, "r", a.lerp(v, leve), b.lerp(w, leve))
			tourner(premier(armature, "neck_01"), "X", 5 + leve * 5)
			tourner(premier(armature, "head"), "X", 4 + leve * 4)
		return pose
	bpy.context.scene.render.fps = 30
	geste(armature, "marche", [(0, debout(13)), (9, debout(0)), (18, debout(-13)), (27, debout(0)), (36, debout(13))])
	geste(armature, "montre", [(0, debout()), (12, debout(0, .25)), (34, debout(0, 1)), (48, debout(0, .96)), (62, debout(0, 1))])
	au_repos(armature)
	print("soeur : %d triangles, %d os" % (nb_triangles(robe), len(armature.data.bones)))
	exporter("soeur.glb", [armature, robe], True)
	return armature, robe


# --- Regarder -------------------------------------------------------------------------

def photographier(fichier, largeur, milieu, hauteur_vue, angle=0):
	sc = bpy.context.scene
	sc.render.engine, sc.cycles.samples = "CYCLES", 16
	sc.cycles.use_denoising = False
	sc.render.resolution_x, sc.render.resolution_y = 1400, 760
	sc.render.threads_mode, sc.render.threads = "FIXED", 8
	w = bpy.data.worlds.new("ciel")
	sc.world, w.use_nodes = w, True
	w.node_tree.nodes["Background"].inputs[0].default_value = (.5, .52, .6, 1)
	s = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", "SUN"))
	s.data.energy, s.rotation_euler = 3, (.8, .3, .5)
	c = bpy.data.objects.new("vue", bpy.data.cameras.new("vue"))
	c.data.type, c.data.ortho_scale = "ORTHO", largeur
	a = math.radians(angle)
	c.location = (milieu + 9 * math.sin(a), -9 * math.cos(a), hauteur_vue + 1)
	c.rotation_euler = (Vector((milieu, 0, hauteur_vue)) - c.location).to_track_quat("-Z", "Y").to_euler()
	for o in (s, c):
		sc.collection.objects.link(o)
	sc.camera, sc.render.filepath = c, fichier
	sc.render.image_settings.file_format = "JPEG"
	bpy.ops.render.render(write_still=True)
	for o in (s, c):
		bpy.data.objects.remove(o)


if __name__ == "__main__":
	images = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else ""
	foule = la_foule()
	if images:
		os.makedirs(images, exist_ok=True)
		peau = bpy.data.materials.new("peau")
		peau.use_nodes = True
		c = peau.node_tree.nodes.new("ShaderNodeVertexColor")
		c.layer_name = "Color"
		peau.node_tree.links.new(c.outputs[0], peau.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
		for k, o in enumerate(foule):
			o.data.materials.append(peau)
			o.location.x = k * 1.1
		for a in (20, 200):
			photographier(os.path.join(images, "foule_%d.jpg" % a), 5.6, 2.2, .95, a)
	armature, _ = la_soeur()
	if images:
		for k, nom in enumerate(("marche", "montre")):
			for p in armature.animation_data.nla_tracks:
				p.mute = p.name != nom
			bpy.context.scene.frame_set(0 if k == 0 else 34)
			photographier(os.path.join(images, "soeur_%s.jpg" % nom), 4.1, 0, 1.0, 25)
			photographier(os.path.join(images, "soeur_%s_pres.jpg" % nom), .95, 0, 1.74, 15)
