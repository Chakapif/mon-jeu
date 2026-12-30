"""Ce que partagent les outils du décor des mines : ouvrir, retoucher les images, ranger, exporter.

Les fichiers téléchargés sont des données non sûres : ils sont seulement lus. Tout tourne dans
Blender sans fenêtre (`blender --background --factory-startup --disable-autoexec`).
"""

import json
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

RES = "res://assets/mines/decor/"
FICHES = {}    # nom du modèle -> ce que la note et l'aperçu en disent
MATIERES = {}  # nom de la matière -> ses images et ses réglages
SORTIE = ""


# --- Ouvrir et découper -------------------------------------------------------------------

def vider():
	bpy.ops.wm.read_factory_settings(use_empty=True)


def ouvrir(fichier):
	"""Une scène neuve avec les mailles du fichier, posées à leur place : nom -> objet."""
	vider()
	bpy.ops.import_scene.gltf(filepath=fichier)
	bpy.context.view_layer.update()
	mailles = {}
	for o in list(bpy.data.objects):
		if o.type != "MESH" or o.name.startswith("Icosphere"):
			continue
		monde = o.matrix_world.copy()
		o.data = o.data.copy()
		o.parent = None
		o.data.transform(monde)
		if monde.determinant() < 0.0:
			o.data.flip_normals()
		o.matrix_world = Matrix()
		mailles[o.name] = o
	for o in list(bpy.data.objects):
		if o.name not in mailles:
			bpy.data.objects.remove(o)
	for nom, o in mailles.items():  # les noms de l'original restent libres pour nos pièces
		o.name = "origine " + nom
	return mailles


def choisir(objets):
	bpy.ops.object.select_all(action="DESELECT")
	for o in objets:
		o.select_set(True)
	bpy.context.view_layer.objects.active = objets[0]


def copie(objet, nom=None):
	double = objet.copy()
	double.data = objet.data.copy()
	bpy.context.scene.collection.objects.link(double)
	if nom:
		double.name = nom
	return double


def reunir(objets, nom):
	if len(objets) > 1:
		choisir(objets)
		bpy.ops.object.join()
	objets[0].name = nom
	objets[0].data.name = nom
	return objets[0]


def bouger(objet, matrice):
	objet.data.transform(matrice)
	if matrice.determinant() < 0.0:
		objet.data.flip_normals()
	objet.data.update()


def bornes(objets):
	points = np.concatenate([np.array([o.matrix_world @ v.co for v in o.data.vertices]) for o in objets])
	return points.min(0), points.max(0)


def poser(objets, echelle, tourne_deg=0.0, centre=True):
	"""Tourne, met à la taille (un nombre, ou x, y, z), puis pose le milieu du bas en zéro."""
	fois = Vector((echelle,) * 3) if isinstance(echelle, (int, float)) else Vector(echelle)
	matrice = Matrix.Diagonal(fois.to_4d()) @ Matrix.Rotation(math.radians(tourne_deg), 4, "Z")
	for o in objets:
		bouger(o, matrice)
	bas, haut = bornes(objets)
	milieu = (bas + haut) / 2.0 if centre else np.zeros(3)
	for o in objets:
		bouger(o, Matrix.Translation((-milieu[0], -milieu[1], -bas[2])))


def alleger(objet, triangles):
	"""Moins de triangles, les mêmes images : la lumière garde les arrondis de l'original."""
	objet.data.calc_loop_triangles()
	avant = len(objet.data.loop_triangles)
	if avant <= triangles:
		return
	temoin = copie(objet)
	souder(objet)
	choisir([objet])
	moins = objet.modifiers.new("moins", "DECIMATE")
	moins.ratio = triangles / avant
	moins.use_collapse_triangulate = True
	bpy.ops.object.modifier_apply(modifier=moins.name)
	garde = objet.modifiers.new("lumiere", "DATA_TRANSFER")
	garde.object = temoin
	garde.use_loop_data = True
	garde.data_types_loops = {"CUSTOM_NORMAL"}
	garde.loop_mapping = "POLYINTERP_NEAREST"
	bpy.ops.object.modifier_apply(modifier=garde.name)
	bpy.data.objects.remove(temoin)


def souder(objet, ecart=0.0005):
	"""Recolle les bords que le format sépare, sinon alléger ouvre des trous."""
	points = np.array([v.co for v in objet.data.vertices])
	maille = bmesh.new()
	maille.from_mesh(objet.data)
	bmesh.ops.remove_doubles(maille, verts=maille.verts, dist=ecart * float((points.max(0) - points.min(0)).max()))
	maille.to_mesh(objet.data)
	maille.free()


def sans_doublon(objet):
	"""Retire les faces dessinées deux fois au même endroit."""
	vues, en_trop = set(), []
	for face in objet.data.polygons:
		cle = tuple(sorted(tuple(round(x, 4) for x in objet.data.vertices[i].co) for i in face.vertices))
		if cle in vues:
			en_trop.append(face.index)
		vues.add(cle)
	maille = bmesh.new()
	maille.from_mesh(objet.data)
	maille.faces.ensure_lookup_table()
	bmesh.ops.delete(maille, geom=[maille.faces[i] for i in en_trop], context="FACES")
	maille.to_mesh(objet.data)
	maille.free()
	return len(en_trop)


def couper(objet, point, normale, garder_devant):
	"""Ne garde que ce qui est d'un côté d'un plan."""
	choisir([objet])
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.mesh.bisect(plane_co=point, plane_no=normale, clear_inner=garder_devant, clear_outer=not garder_devant, use_fill=False)
	bpy.ops.object.mode_set(mode="OBJECT")


def morceaux(objet):
	"""Un objet par morceau qui ne touche pas les autres."""
	choisir([objet])
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.mesh.remove_doubles(threshold=0.01)
	bpy.ops.mesh.separate(type="LOOSE")
	bpy.ops.object.mode_set(mode="OBJECT")
	return list(bpy.context.selected_objects)


def boite(nom, taille, pied=(0, 0, 0), biseau=0.0, carreau_m=0.0):
	"""Un bloc posé sur son pied, ses images à [carreau_m] mètres par carreau."""
	bpy.ops.mesh.primitive_cube_add(size=1.0)
	o = bpy.context.active_object
	o.name = nom
	o.data.name = nom
	bouger(o, Matrix.Translation((pied[0], pied[1], pied[2] + taille[2] / 2.0)) @ Matrix.Diagonal((*taille, 1.0)))
	if biseau > 0.0:
		b = o.modifiers.new("biseau", "BEVEL")
		b.width = biseau
		b.segments = 1
		bpy.ops.object.modifier_apply(modifier=b.name)
	if carreau_m > 0.0:
		uv = o.data.uv_layers[0].data
		for face in o.data.polygons:
			axe = max(range(3), key=lambda i: abs(face.normal[i]))
			a, b = [(1, 2), (0, 2), (0, 1)][axe]
			for boucle in face.loop_indices:
				p = o.data.vertices[o.data.loops[boucle].vertex_index].co
				uv[boucle].uv = (p[a] / carreau_m, p[b] / carreau_m)
	return o


# --- Les images -----------------------------------------------------------------------------

def pixels(image):
	"""Tableau [ligne du bas d'abord, colonne, rouge vert bleu opacité], de 0 à 1."""
	if isinstance(image, str):
		image = bpy.data.images[image]
	large, haut = image.size
	tout = np.empty(large * haut * 4, dtype=np.float32)
	image.pixels.foreach_get(tout)
	return tout.reshape(haut, large, 4)


def reduire(p, cote):
	"""Moyenne par paquets : les images d'origine sont des puissances de deux."""
	fois = p.shape[1] // cote
	if fois <= 1:
		return p
	return p[:p.shape[0] // fois * fois].reshape(p.shape[0] // fois, fois, p.shape[1] // fois, fois, p.shape[2]).mean((1, 3))


def ecrire(p, nom, qualite=88):
	haut, large = p.shape[:2]
	opaque = p.shape[2] == 3 or p[..., 3].min() > 0.999
	image = bpy.data.images.new("sortie", large, haut, alpha=not opaque)
	plein = np.ones((haut, large, 4), dtype=np.float32)
	plein[..., :p.shape[2]] = np.clip(p, 0.0, 1.0)
	image.pixels.foreach_set(plein.ravel())
	image.file_format = "WEBP"
	chemin = os.path.join(SORTIE, nom + ".webp")
	image.filepath_raw = chemin
	image.save(filepath=chemin, quality=qualite)
	bpy.data.images.remove(image)
	return nom + ".webp"


def gris(p):
	return p[..., :3] @ np.array([0.299, 0.587, 0.114], dtype=np.float32)


def adoucir(p, couleur=0.55, plafond=0.45, clair=1.0, teinte=(1.0, 1.0, 1.0)):
	"""Moins de couleur, les blancs rabattus au-dessus du [plafond], puis teinté."""
	p = p.copy()
	g = gris(p)[..., None]
	rgb = g + (p[..., :3] - g) * couleur
	trop = np.maximum(g - plafond, 0.0)
	rgb = rgb * ((g - trop * 0.75) / np.maximum(g, 1e-4))
	p[..., :3] = rgb * clair * np.array(teinte, dtype=np.float32)
	return p


def renormer(p):
	n = p[..., :3] * 2.0 - 1.0
	n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-4)
	sortie = np.ones((*p.shape[:2], 3), dtype=np.float32)
	sortie[..., :3] = n * 0.5 + 0.5
	return sortie


def matiere(nom, couleur, relief=None, orm=None, cotes=(1024, 1024, 512), rugueux=(0.0, 1.0), metal=0.0, creux=True, **reglages):
	"""Écrit les images et la matière partagée <nom>.tres. [orm] : creux, rugosité et métal, dans cet ordre."""
	fiche = {"images": {}, **reglages}
	fiche["images"]["image"] = ecrire(reduire(couleur, cotes[0]), nom)
	if relief is not None:
		fiche["images"]["relief"] = ecrire(renormer(reduire(relief, cotes[1])), nom + "_relief", 90)
	if orm is not None:
		trois = reduire(orm, cotes[2])[..., :3].copy()
		if not creux:
			trois[..., 0] = 1.0
		trois[..., 1] = np.clip(rugueux[0] + trois[..., 1] * rugueux[1], 0.0, 1.0)
		trois[..., 2] *= metal
		fiche["images"]["orm"] = ecrire(trois, nom + "_orm", 82)
		fiche["metal"] = metal > 0.0
	MATIERES[nom] = fiche
	ecrire_matiere(nom, fiche)


def ecrire_matiere(nom, fiche):
	"""La matière Godot. Ses images portent son nom : <nom>, <nom>_relief et <nom>_orm."""
	images = fiche.get("images", {})
	genre = "ORMMaterial3D" if "orm" in images else "StandardMaterial3D"
	lignes = ['[gd_resource type="%s" format=3]' % genre, ""]
	for id_, chemin in list(images.items()) + list(fiche.get("du_depot", {}).items()):
		lignes.append('[ext_resource type="Texture2D" path="%s" id="%s"]' % (chemin if chemin.startswith("res://") else RES + chemin, id_))
	if lignes[-1]:
		lignes.append("")
	lignes += ["[resource]", 'resource_name = "%s"' % nom]
	toutes = {**images, **fiche.get("du_depot", {})}
	if "image" in toutes:
		lignes.append('albedo_texture = ExtResource("image")')
	if "orm" in images:
		lignes += ['orm_texture = ExtResource("orm")', "ao_enabled = true"]
		if fiche.get("metal"):
			lignes.append("metallic = 1.0")
	if "relief" in toutes:
		lignes += ["normal_enabled = true", 'normal_texture = ExtResource("relief")']
	if "lueur" in images:
		lignes += ["emission_enabled = true", 'emission_texture = ExtResource("lueur")']
	lignes += fiche.get("lignes", [])
	if images:
		lignes.append("texture_filter = 5")
	with open(os.path.join(SORTIE, nom + ".tres"), "w") as f:
		f.write("\n".join(lignes) + "\n")


# --- Peindre dans les points : une seule matière pour tout le petit décor ------------------

def lineaire(rgb):
	rgb = np.asarray(rgb, dtype=np.float32)
	return np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)


def peindre(objet, couleurs):
	"""[couleurs] : une par coin de face, telles qu'on les voit. L'ombre des creux s'y ajoute."""
	attribut = objet.data.color_attributes.new("Couleur", "FLOAT_COLOR", "CORNER")
	objet.data.color_attributes.active_color = attribut
	objet.data.color_attributes.render_color_index = 0
	attribut.data.foreach_set("color", np.ones(len(objet.data.loops) * 4, dtype=np.float32))
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = 48
	scene.render.threads_mode = "FIXED"
	scene.render.threads = 6
	if not objet.data.materials:
		objet.data.materials.append(bpy.data.materials.new("cuisson"))
	choisir([objet])
	bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
	ombre = np.empty(len(objet.data.loops) * 4, dtype=np.float32)
	attribut.data.foreach_get("color", ombre)
	ombre = 0.35 + 0.65 * ombre.reshape(-1, 4)[:, :1]
	fini = np.ones((len(objet.data.loops), 4), dtype=np.float32)
	fini[:, :3] = lineaire(np.clip(couleurs, 0.0, 1.0)) * ombre
	attribut.data.foreach_set("color", fini.ravel())


def couleurs_de_la_palette(objet, image, change):
	"""La couleur de chaque face dans l'image-palette, passée par [change](rgb)."""
	p = pixels(image)
	uv = np.empty(len(objet.data.loops) * 2, dtype=np.float32)
	objet.data.uv_layers[0].data.foreach_get("uv", uv)
	uv = uv.reshape(-1, 2) % 1.0
	pris = p[(uv[:, 1] * (p.shape[0] - 1)).astype(int), (uv[:, 0] * (p.shape[1] - 1)).astype(int), :3]
	return change(pris)


# --- Ranger -----------------------------------------------------------------------------------

def habiller(objets, nom):
	for o in objets:
		o.data.materials.clear()
		o.data.materials.append(bpy.data.materials.get(nom) or bpy.data.materials.new(nom))


def garder_les_attributs(objet, peint):
	"""Une seule carte d'images, et les couleurs seulement si la matière les lit."""
	calques = objet.data.uv_layers
	while len(calques) > (0 if peint else 1):
		calques.remove(calques[-1])
	if not peint:
		while objet.data.color_attributes:
			objet.data.color_attributes.remove(objet.data.color_attributes[0])


def sortir(nom, objets, note="", gestes=()):
	"""Un modèle : <nom>.glb, sans image dedans. Ses matières sont celles du dossier."""
	assert not any("." in o.name for o in objets), [o.name for o in objets]
	for o in objets:
		garder_les_attributs(o, o.data.materials and o.data.materials[0].name == "peint")
		o.data.name = o.name
	parents = []
	for o in objets:
		while o.parent is not None:
			o = o.parent
			if o not in parents:
				parents.append(o)
	choisir(objets + parents)
	chemin = os.path.join(SORTIE, nom + ".glb")
	bpy.ops.export_scene.gltf(filepath=chemin, export_format="GLB", export_yup=True, use_selection=True,
		export_materials="EXPORT", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=bool(gestes),
		export_animation_mode="ACTIONS", export_force_sampling=True, export_optimize_animation_size=True)
	bas, haut = bornes(objets)
	triangles = {}
	for o in objets:
		o.data.calc_loop_triangles()
		triangles[o.name] = len(o.data.loop_triangles)
	FICHES[nom] = {"objets": triangles, "triangles": sum(triangles.values()), "matieres": sorted({m.name for o in objets for m in o.data.materials}),
		"x": [round(float(bas[0]), 3), round(float(haut[0]), 3)], "y": [round(float(bas[2]), 3), round(float(haut[2]), 3)],
		"z": [round(float(-haut[1]), 3), round(float(-bas[1]), 3)], "ko": os.path.getsize(chemin) // 1024, "note": note, "gestes": list(gestes)}
	f = FICHES[nom]
	print("MODELE %-26s %6d triangles  %5.2f x %5.2f x %5.2f m  %4d Ko  %s" % (nom, f["triangles"], f["x"][1] - f["x"][0], f["y"][1] - f["y"][0],
		f["z"][1] - f["z"][0], f["ko"], ", ".join(f["matieres"])), flush=True)
	for o in objets + parents:  # le modèle suivant peut reprendre les mêmes noms
		bpy.data.objects.remove(o)


def rendre_les_fiches(chemin):
	deja = json.load(open(chemin)) if os.path.exists(chemin) else {"modeles": {}, "matieres": {}}
	deja["modeles"].update(FICHES)
	deja["matieres"].update(MATIERES)
	with open(chemin, "w") as f:
		json.dump(deja, f, ensure_ascii=False, indent="\t", sort_keys=True)
