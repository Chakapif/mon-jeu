"""commun.py : ce que partagent les outils de Talos (ouvrir l'original, le mettre debout à sa taille, le photographier). Une bibliothèque, pas une commande."""
import math
import os
import sys
import tempfile
import time
import zipfile
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from chemins_surs import verifier_chemins  # noqa: E402

ORIGINE = "e83fe25964c18d82/steampunk_clockwork_golem_automaton.zip"
HAUTEUR_M = 11.0
T0 = time.time()


def dire(*mots):
	print("[talos %4ds]" % (time.time() - T0), *mots, flush=True)


def ouvrir_l_original():
	"""L'original de la banque, réuni en un seul maillage soudé, debout, à 11 m, les pieds à 0, face à -Y de Blender (+Z du jeu)."""
	bpy.ops.wm.read_factory_settings(use_empty=True)
	source = os.path.join(os.environ["BANQUE"], ORIGINE)
	dossier = tempfile.mkdtemp(prefix="talos-origine-")
	racine = os.path.realpath(dossier)
	with zipfile.ZipFile(source) as archive:
		for nom in archive.namelist():
			if not Path(dossier, nom).resolve().is_relative_to(racine):
				raise SystemExit("archive refusée : " + nom)
		archive.extractall(dossier)
	fichier = os.path.join(dossier, "scene.gltf")
	verifier_chemins(fichier, dossier)
	bpy.ops.import_scene.gltf(filepath=fichier, merge_vertices=True)
	mailles = [o for o in bpy.context.scene.objects if o.type == "MESH"]
	for o in mailles:
		monde = o.matrix_world.copy()
		o.parent = None
		o.data.transform(monde)
		o.matrix_world = Matrix()
	for o in list(bpy.context.scene.objects):
		if o not in mailles:
			bpy.data.objects.remove(o)
	bpy.ops.object.select_all(action="DESELECT")
	for o in mailles:
		o.select_set(True)
	bpy.context.view_layer.objects.active = mailles[0]
	bpy.ops.object.join()
	talos = bpy.context.view_layer.objects.active
	talos.name = "origine"
	bas, haut = bornes(talos)
	# Les 21 morceaux ne sont qu'un découpage technique (65 535 sommets chacun) : on les ressoude.
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.mesh.remove_doubles(threshold=(haut - bas).length * 1e-6)
	bpy.ops.object.mode_set(mode="OBJECT")
	echelle = HAUTEUR_M / (haut.z - bas.z)
	talos.data.transform(Matrix.Scale(echelle, 4) @ Matrix.Translation(-Vector(((bas.x + haut.x) / 2, (bas.y + haut.y) / 2, bas.z))))
	bas, haut = bornes(talos)
	dire("origine : %d triangles, %d sommets, boîte %s à %s" % (len(talos.data.polygons), len(talos.data.vertices),
		[round(x, 2) for x in bas], [round(x, 2) for x in haut]))
	return talos


def sommets(o):
	v = np.empty(len(o.data.vertices) * 3, "f")
	o.data.vertices.foreach_get("co", v)
	return v.reshape(-1, 3)


def triangles(o):
	o.data.calc_loop_triangles()
	t = np.empty(len(o.data.loop_triangles) * 3, "i")
	o.data.loop_triangles.foreach_get("vertices", t)
	return t.reshape(-1, 3)


def bornes(o):
	v = sommets(o)
	return Vector(v.min(0).tolist()), Vector(v.max(0).tolist())


def lumiere():
	"""Un soleil de trois quarts et un ciel gris : assez pour juger une forme et une matière."""
	scene = bpy.context.scene
	monde = bpy.data.worlds.new("ciel")
	monde.use_nodes = True
	monde.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.6, 0.68, 1)
	monde.node_tree.nodes["Background"].inputs[1].default_value = 0.9
	scene.world = monde
	soleil = bpy.data.lights.new("soleil", "SUN")
	soleil.energy = 3.2
	soleil.angle = math.radians(6)
	lampe = bpy.data.objects.new("soleil", soleil)
	lampe.rotation_euler = (math.radians(52), 0, math.radians(-38))
	scene.collection.objects.link(lampe)
	return lampe


def photographier(fichier, angle_deg, centre, hauteur_vue_m, large_px=900, haut_px=1100, prises=24, plongee_deg=0.0):
	"""Une vue sans perspective, caméra tournée de [angle_deg] autour de l'axe vertical (0 : de face, le modèle regardant -Y)."""
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = prises
	scene.cycles.use_denoising = False
	scene.render.threads_mode = "FIXED"
	scene.render.threads = int(os.environ.get("FILS", 4))
	scene.render.resolution_x = large_px
	scene.render.resolution_y = haut_px
	scene.render.resolution_percentage = 100
	scene.render.image_settings.file_format = "JPEG"
	scene.render.image_settings.quality = 90
	scene.view_settings.view_transform = "Standard"
	if scene.camera is None:
		donnees = bpy.data.cameras.new("vue")
		donnees.type = "ORTHO"
		scene.camera = bpy.data.objects.new("vue", donnees)
		scene.collection.objects.link(scene.camera)
	camera = scene.camera
	camera.data.ortho_scale = hauteur_vue_m
	camera.data.sensor_fit = "VERTICAL"
	camera.data.clip_end = 500
	a = math.radians(angle_deg)
	p = math.radians(plongee_deg)
	sens = Vector((math.sin(a) * math.cos(p), -math.cos(a) * math.cos(p), math.sin(p)))
	camera.location = Vector(centre) + sens * 80
	camera.rotation_euler = (-sens).to_track_quat("-Z", "Y").to_euler()
	scene.render.filepath = fichier
	bpy.ops.render.render(write_still=True)
	dire("photo", fichier)
