"""fabriquer_avion.py : un avion de la banque, allégé pièce par pièce et usé, prêt pour le jeu.

  python3 outils/avion/fabriquer_avion.py <archive.zip de Sketchfab> <sortie.glb> [triangles] [peau]

Demande bpy (Blender 4.5 ou plus), numpy et PIL. Chaque pièce garde son nom, sa place et ses
animations (gouvernes, train, trappes, tuyère) : seule sa maille est allégée, d'autant plus
qu'elle est grosse, pour viser [triangles] (70 000) en tout. Godot fait lui-même les versions
de loin (meshes/generate_lods). Les images passent à [peau] pixels au plus (4096), celles du
cockpit à 1024. La peinture est usée : crasse, coulures, éclats où le métal se voit, un métal
un peu moins brillant ; les lignes de panneaux restent. Écrit à côté de la sortie un .json : les
triangles avant et après, la taille de l'avion, ses animations. L'archive est lue dans un
dossier neuf, rien n'y est exécuté.
"""
import json
import os
import shutil
import sys
import tempfile
import zipfile

import numpy as np
from PIL import Image, ImageFilter

Image.MAX_IMAGE_PIXELS = None
COCKPIT_PX = 1024
GRAINE = 41


def bruit(taille, echelle, graine):
	"""Un bruit doux de 0 à 1, à la taille donnée : du hasard agrandi, flou."""
	rng = np.random.default_rng(graine)
	petit = max(2, taille // echelle)
	a = Image.fromarray((rng.random((petit, petit)) * 255).astype(np.uint8))
	a = a.resize((taille, taille), Image.BICUBIC).filter(ImageFilter.GaussianBlur(max(1, echelle // 8)))
	return np.asarray(a, dtype=np.float32) / 255.0


def user_la_peau(couleur, metal_rugo):
	"""La peinture usée, en place : couleur (RGB) et metallicRoughness (G rugosité, B métal)."""
	img = Image.open(couleur).convert("RGB")
	n = img.size[0]
	c = np.asarray(img, dtype=np.float32) / 255.0
	crasse = bruit(n, 256, GRAINE) * 0.6 + bruit(n, 48, GRAINE + 1) * 0.4
	rng = np.random.default_rng(GRAINE + 2)
	# Coulures : des traits fins qui descendent dans l'image, plus sombres en haut.
	colonnes = (rng.random(n) > 0.965).astype(np.float32) * rng.random(n)
	traits = np.asarray(Image.fromarray((np.tile(colonnes, (n, 1)) * 255).astype(np.uint8))
		.filter(ImageFilter.GaussianBlur(1.2)), dtype=np.float32) / 255.0
	traits *= bruit(n, 64, GRAINE + 3) > 0.55
	sale = 1.0 - 0.22 * np.clip(crasse - 0.35, 0, 1) - 0.18 * traits
	# Éclats : de petites taches claires, le métal nu sous la peinture.
	eclats = (bruit(n, 6, GRAINE + 4) > 0.83) & (bruit(n, 96, GRAINE + 5) > 0.5)
	c = c * sale[..., None] * np.array([1.0, 0.99, 0.96])  # un peu passé, vers le brun
	nu = np.array([0.55, 0.56, 0.57])
	c[eclats] = c[eclats] * 0.35 + nu * 0.65
	Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8)).save(couleur, quality=92)
	if metal_rugo and os.path.exists(metal_rugo):
		m = Image.open(metal_rugo).convert("RGB")
		m = m.resize((n, n), Image.LANCZOS) if m.size[0] != n else m
		mr = np.asarray(m, dtype=np.float32) / 255.0
		mr[..., 1] = np.clip(mr[..., 1] + 0.12 + 0.15 * crasse + 0.1 * traits, 0, 1)
		mr[..., 1][eclats] = 0.35
		mr[..., 2][eclats] = 0.95
		Image.fromarray((mr * 255).astype(np.uint8)).save(metal_rugo)


def reduire(chemin, cote):
	img = Image.open(chemin)
	if max(img.size) > cote:
		f = cote / max(img.size)
		img = img.resize((max(1, round(img.size[0] * f)), max(1, round(img.size[1] * f))), Image.LANCZOS)
		img.save(chemin, quality=92) if chemin.lower().endswith((".jpg", ".jpeg")) else img.save(chemin)


def preparer_les_images(dossier, peau):
	textures = os.path.join(dossier, "textures")
	couleur = metal = None
	for nom in sorted(os.listdir(textures)):
		chemin = os.path.join(textures, nom)
		reduire(chemin, COCKPIT_PX if "cockpit" in nom.lower() or "lamp" in nom.lower() else peau)
		bas = nom.lower()
		if "skin" in bas and "basecolor" in bas:
			couleur = chemin
		elif "skin" in bas and "metallicroughness" in bas:
			metal = chemin
	if couleur:
		user_la_peau(couleur, metal)
	return couleur


def triangles(obj):
	return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def fabriquer(archive, sortie, cible=70000, peau=4096):
	import bpy
	dossier = tempfile.mkdtemp(prefix="avion_")
	with zipfile.ZipFile(archive) as z:
		for membre in z.namelist():
			if membre.startswith("/") or ".." in membre.split("/"):
				raise SystemExit("chemin refusé dans l'archive : " + membre)
		z.extractall(dossier)
	gltf = next(os.path.join(r, f) for r, _, fs in os.walk(dossier) for f in fs if f.endswith((".gltf", ".glb")))
	peinte = preparer_les_images(os.path.dirname(gltf), peau)
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=gltf)
	mailles = [o for o in bpy.context.scene.objects if o.type == "MESH"]
	avant = {o.name: triangles(o) for o in mailles}
	total = sum(avant.values())
	petits = sum(t for t in avant.values() if t <= 1500)
	gros = total - petits
	part = min(1.0, max(0.02, (cible - petits) / max(gros, 1)))
	for o in mailles:
		if avant[o.name] > 1500 and part < 1.0:
			if o.data.users > 1:  # une maille partagée : chaque pièce garde la sienne
				o.data = o.data.copy()
			# Un peu moins fort sur les petites pièces, plus sur la coque.
			r = min(1.0, part * (1.0 + 0.6 * (1500 / avant[o.name]) ** 0.3))
			mod = o.modifiers.new("allegee", "DECIMATE")
			mod.ratio = r
			mod.use_collapse_triangulate = True
			bpy.context.view_layer.objects.active = o
			for autre in bpy.context.selected_objects:
				autre.select_set(False)
			o.select_set(True)
			bpy.ops.object.modifier_apply(modifier=mod.name)
	apres = {o.name: triangles(o) for o in mailles}
	coins = []
	for o in mailles:
		for v in o.bound_box:
			coins.append(o.matrix_world @ __import__("mathutils").Vector(v))
	bas = [min(c[i] for c in coins) for i in range(3)]
	haut = [max(c[i] for c in coins) for i in range(3)]
	os.makedirs(os.path.dirname(os.path.abspath(sortie)), exist_ok=True)
	bpy.ops.export_scene.gltf(filepath=sortie, export_format="GLB", export_animations=True,
		export_image_format="WEBP", export_image_quality=90, export_apply=True, export_yup=True)
	bilan = {"archive": os.path.basename(archive), "triangles_avant": total, "triangles_apres": sum(apres.values()),
		"part": round(part, 4), "taille_m_blender_xyz": [round(h - b, 2) for b, h in zip(bas, haut)],
		"animations": sorted(a.name for a in bpy.data.actions), "peau_usee": os.path.basename(peinte or ""),
		"pieces": {n: [avant[n], apres[n]] for n in sorted(avant, key=lambda k: -avant[k])},
		"octets": os.path.getsize(sortie)}
	with open(os.path.splitext(sortie)[0] + ".json", "w") as f:
		json.dump(bilan, f, ensure_ascii=False, indent=1)
	print(json.dumps({k: v for k, v in bilan.items() if k != "pieces"}, ensure_ascii=False))
	shutil.rmtree(dossier, ignore_errors=True)


if __name__ == "__main__":
	if len(sys.argv) < 3:
		raise SystemExit(__doc__)
	fabriquer(sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 70000,
		int(sys.argv[4]) if len(sys.argv) > 4 else 4096)
