"""alleger.py : Talos allégé, d'un seul bloc, dépliage neuf, et les images de l'original recuites dessus.

    python3 outils/talos/alleger.py <dossier de sortie> [triangles 56000] [image 4096] [forme.npz d'essai]

L'original a deux millions de triangles et un dépliage en miettes : on réduit le maillage (l'œil et la grande
roue de la poitrine gardent deux fois plus de matière que le reste), on le déplie à neuf, puis on recuit
depuis l'original la couleur, le relief, le métal et la rugosité, et l'ombre des creux. Les rivets passent
dans le relief. Un coin de l'image reste libre pour la matière sombre des articulations (decouper.py).

Écrit leger.glb (sans image), couleur.webp et relief.webp (4096), orm.webp (ombre, rugosité, métal) et touche.webp (2048 ;
blanc là où l'original a été retrouvé), et leger-face.jpg, -trois-quarts, -profil, -dos, -buste aux mêmes
cadrages que regarder.py. Le dernier argument remplace l'original par une forme d'essai sans image.
"""
import os
import sys

import bpy
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import commun  # noqa: E402

mots = sys.argv[1:]
sortie = mots[0]
voulus = int(mots[1]) if len(mots) > 1 else 56000
cote = int(mots[2]) if len(mots) > 2 else 4096
essai = mots[3] if len(mots) > 3 else ""
os.makedirs(sortie, exist_ok=True)
## La part de l'image gardée pour le dépliage ; le reste est pour les articulations.
PART_DEPLIEE = 0.97
## Le devant du coffre : l'œil et la grande roue (mètres, Talos regarde -Y).
FIN = {"x": 1.9, "y": -1.0, "bas": 5.7, "haut": 10.3}
CAGE_M = 0.08
RAYON_M = 0.22


def actif(o):
	bpy.ops.object.select_all(action="DESELECT")
	o.select_set(True)
	bpy.context.view_layer.objects.active = o


if essai:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	forme = np.load(essai)
	maille = bpy.data.meshes.new("origine")
	maille.from_pydata(forme["sommets"].tolist(), [], forme["triangles"].tolist())
	origine = bpy.data.objects.new("origine", maille)
	bpy.context.scene.collection.objects.link(origine)
	matiere = bpy.data.materials.new("essai")
	matiere.use_nodes = True
	maille.materials.append(matiere)
else:
	origine = commun.ouvrir_l_original()
for p in origine.data.polygons:
	p.use_smooth = True
avant = len(origine.data.polygons)

# --- Réduire ---------------------------------------------------------------------------
leger = origine.copy()
leger.data = origine.data.copy()
leger.name = "talos"
bpy.context.scene.collection.objects.link(leger)
leger.data.materials.clear()
while leger.data.uv_layers:
	leger.data.uv_layers.remove(leger.data.uv_layers[0])
while leger.data.color_attributes:
	leger.data.color_attributes.remove(leger.data.color_attributes[0])
actif(leger)
if leger.data.has_custom_normals:
	bpy.ops.mesh.customdata_custom_splitnormals_clear()
V = commun.sommets(leger)
fin = (np.abs(V[:, 0]) < FIN["x"]) & (V[:, 1] < FIN["y"]) & (V[:, 2] > FIN["bas"]) & (V[:, 2] < FIN["haut"])
poids = leger.vertex_groups.new(name="matiere")
poids.add(np.flatnonzero(~fin).tolist(), 1.0, "REPLACE")
poids.add(np.flatnonzero(fin).tolist(), 0.5, "REPLACE")
commun.dire("devant du coffre : %d sommets sur %d gardent plus de matière" % (fin.sum(), len(V)))
reduction = leger.modifiers.new("alleger", "DECIMATE")
reduction.ratio = voulus / avant
reduction.use_collapse_triangulate = True
reduction.vertex_group = "matiere"
reduction.vertex_group_factor = 2.0
bpy.ops.object.modifier_apply(modifier="alleger")
leger.vertex_groups.remove(leger.vertex_groups["matiere"])
V = commun.sommets(leger)
C = V[commun.triangles(leger)].mean(1)
devant = (np.abs(C[:, 0]) < FIN["x"]) & (C[:, 1] < FIN["y"]) & (C[:, 2] > FIN["bas"]) & (C[:, 2] < FIN["haut"])
commun.dire("réduit : %d -> %d triangles, dont %d au devant du coffre" % (avant, len(leger.data.polygons), devant.sum()))

# --- Déplier ---------------------------------------------------------------------------
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=np.radians(89), island_margin=0.0, area_weight=0.0)
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.average_islands_scale()
# Les îlots sont des milliers : rangés au plus serré, selon leur vraie forme, ils remplissent 42 % de l'image au lieu de 24.
bpy.ops.uv.pack_islands(margin=0.0008, shape_method="CONCAVE", rotate=True, margin_method="FRACTION")
bpy.ops.object.mode_set(mode="OBJECT")
uv = np.empty(len(leger.data.loops) * 2, "f")
leger.data.uv_layers[0].data.foreach_get("uv", uv)
uv *= PART_DEPLIEE
leger.data.uv_layers[0].data.foreach_set("uv", uv)
coins = uv.reshape(-1, 3, 2)
aire = np.abs((coins[:, 1, 0] - coins[:, 0, 0]) * (coins[:, 2, 1] - coins[:, 0, 1]) - (coins[:, 1, 1] - coins[:, 0, 1]) * (coins[:, 2, 0] - coins[:, 0, 0])).sum() / 2
for p in leger.data.polygons:
	p.use_smooth = True
commun.dire("déplié : uv de %.3f à %.3f, %.0f %% de l'image remplis" % (uv.min(), uv.max(), 100.0 * aire))

# --- Recuire ---------------------------------------------------------------------------
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.use_denoising = False
scene.render.threads_mode = "FIXED"
scene.render.threads = int(os.environ.get("FILS", 4))
scene.render.bake.margin = 6

matiere = bpy.data.materials.new("talos")
matiere.use_nodes = True
noeuds = matiere.node_tree.nodes
liens = matiere.node_tree.links
bsdf = noeuds["Principled BSDF"]
leger.data.materials.append(matiere)


def image(nom, couleur, taille=0):
	taille = taille or cote
	i = bpy.data.images.new("talos_" + nom, taille, taille, alpha=False)
	i.colorspace_settings.name = "sRGB" if couleur else "Non-Color"
	noeud = noeuds.new("ShaderNodeTexImage")
	noeud.image = i
	return noeud


def cuire(noeud, genre, prises, **plus):
	scene.cycles.samples = prises
	for n in noeuds:
		n.select = False
	noeud.select = True
	noeuds.active = noeud
	bpy.ops.object.select_all(action="DESELECT")
	origine.select_set(True)
	leger.select_set(True)
	bpy.context.view_layer.objects.active = leger
	bpy.ops.object.bake(type=genre, use_selected_to_active=True, cage_extrusion=CAGE_M, max_ray_distance=RAYON_M, margin=6, use_clear=True, **plus)
	commun.dire("cuit :", noeud.image.name)


def pixels(noeud):
	taille = noeud.image.size[0]
	px = np.empty(taille * taille * 4, "f")
	noeud.image.pixels.foreach_get(px)
	return px.reshape(taille, taille, 4)[::-1, :, :3]


# L'original montre tour à tour, comme une lumière propre : sa couleur, son métal et sa rugosité, puis du blanc.
source = origine.data.materials[0].node_tree
sortie_matiere = next(n for n in source.nodes if n.type == "OUTPUT_MATERIAL")
surface = sortie_matiere.inputs["Surface"].links[0].from_socket
lueur = source.nodes.new("ShaderNodeEmission")


def image_d_origine(mot):
	for n in source.nodes:
		if n.type == "TEX_IMAGE" and n.image is not None and mot in n.image.name.lower():
			return n
	return None


def montrer(mot):
	for lien in list(lueur.inputs["Color"].links):
		source.links.remove(lien)
	noeud = image_d_origine(mot) if mot else None
	if noeud is not None:
		source.links.new(noeud.outputs["Color"], lueur.inputs["Color"])
	else:
		lueur.inputs["Color"].default_value = (1, 1, 1, 1) if not mot else (0.6, 0.45, 0.2, 1)
	source.links.new(lueur.outputs[0], sortie_matiere.inputs["Surface"])


couleur = image("couleur", True)
montrer("basecolor")
cuire(couleur, "EMIT", 2)
metal = image("metal", False, cote // 2)
montrer("metallicroughness")
cuire(metal, "EMIT", 2)
touche = image("touche", False, cote // 2)
montrer("")
cuire(touche, "EMIT", 1)
source.links.new(surface, sortie_matiere.inputs["Surface"])
relief = image("relief", False)
cuire(relief, "NORMAL", 2, normal_space="TANGENT")
ombre = image("ombre", False, cote // 2)
if scene.world is None:
	scene.world = bpy.data.worlds.new("monde")
scene.world.light_settings.distance = 0.7
cuire(ombre, "AO", 16)

T = pixels(touche)[:, :, 0]
commun.dire("l'original est retrouvé sur %.1f %% de l'image" % (100.0 * float((T > 0.5).mean())))


def ecrire(nom, tableau):
	Image.fromarray(np.clip(tableau * 255.0 + 0.5, 0, 255).astype("u1")).save(os.path.join(sortie, nom), lossless=True)
	commun.dire("écrit", nom)


def vers_srgb(a):
	return np.where(a <= 0.0031308, a * 12.92, 1.055 * np.maximum(a, 1e-9) ** (1 / 2.4) - 0.055)


M = pixels(metal)
O = pixels(ombre)[:, :, 0]
orm = np.dstack([O, M[:, :, 1], M[:, :, 2]])
ecrire("couleur.webp", vers_srgb(pixels(couleur)))
ecrire("relief.webp", pixels(relief))
ecrire("orm.webp", orm)
ecrire("touche.webp", np.dstack([T, T, T]))

# --- Le maillage, sans image -------------------------------------------------------------
bpy.data.objects.remove(origine)
for nom, noeud in (("couleur", couleur), ("relief", relief), ("orm", metal)):
	noeud.image = bpy.data.images.load(os.path.join(sortie, nom + ".webp"))
	noeud.image.colorspace_settings.name = "sRGB" if nom == "couleur" else "Non-Color"
liens.new(couleur.outputs["Color"], bsdf.inputs["Base Color"])
separe = noeuds.new("ShaderNodeSeparateColor")
liens.new(metal.outputs["Color"], separe.inputs[0])
liens.new(separe.outputs[1], bsdf.inputs["Roughness"])
liens.new(separe.outputs[2], bsdf.inputs["Metallic"])
bosse = noeuds.new("ShaderNodeNormalMap")
liens.new(relief.outputs["Color"], bosse.inputs["Color"])
liens.new(bosse.outputs[0], bsdf.inputs["Normal"])

commun.lumiere()
centre = (0.0, 0.0, commun.HAUTEUR_M / 2)
for nom, angle in (("face", 0),) if essai else (("face", 0), ("trois-quarts", 35), ("profil", 90), ("dos", 180)):
	commun.photographier(os.path.join(sortie, "leger-%s.jpg" % nom), angle, centre, 12.0)
if not essai:
	commun.photographier(os.path.join(sortie, "leger-buste.jpg"), 0, (0.0, 0.0, 8.0), 6.0, 1400, 1400, prises=32)

leger.data.materials.clear()
actif(leger)
bpy.ops.export_scene.gltf(filepath=os.path.join(sortie, "leger.glb"), use_selection=True, export_format="GLB",
	export_tangents=False, export_animations=False, export_materials="NONE", export_yup=True)
commun.dire("FINI : leger.glb, %d triangles, %.2f Mo" % (len(leger.data.polygons), os.path.getsize(os.path.join(sortie, "leger.glb")) / 1e6))
