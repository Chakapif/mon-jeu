"""alleger_elephant.py : l'éléphant d'Afrique (« African Elephant Bull - Rigged & Animated », Animal Animator), allégé, tel quel.

    python -I outils/elephant/alleger_elephant.py -- scene.gltf dossier_de_sortie [triangles 40000] [ombre 3000]
    (ou : blender -b --factory-startup -P outils/elephant/alleger_elephant.py -- …)

scene.gltf : l'original de Sketchfab (le .zip de la banque, ouvert dans un dossier vide). Rien n'est resculpté,
ni la forme, ni la peau, ni les gestes. Ce qui change :
 - à sa vraie taille (3,38 m au garrot) : Sketchfab le réduisait à 0,556 ;
 - la peau allégée à « triangles », les yeux réunis et allégés ; une « Ombre » de « ombre » triangles sur le même
   squelette, rentrée d'un doigt dans la peau, pour une ombre simple (le jeu la montre en ombre seule) ;
 - des noms courts : os (« DEF-pes.L_83 » devient « pes_L »), gestes (repos, marche, course, mange, attaque),
   morceaux (Elephant, Yeux, Ombre), matières (peau, oeil) ;
 - les images à part, en WebP : couleur et relief en 2048, rugosité en 1024, œil en 512. Le .glb n'en garde aucune ;
   peau.tres et oeil.tres les reprennent, elephant_afrique.tscn les pose (assets/creatures/elephant_afrique/).
"""
import os
import re
import sys

import bpy
import numpy as np
from PIL import Image

a = sys.argv[sys.argv.index("--") + 1:]
entree, sortie = a[0], a[1]
voulus = int(a[2]) if len(a) > 2 else 40000
ombre_voulue = int(a[3]) if len(a) > 3 else 3000
RENTREE = 0.012  # m : l'ombre passe sous la peau, sinon elle noircirait le côté éclairé
GESTES = {"01_Idle": "repos", "02_Walk": "marche", "03_Run": "course", "04_Eating": "mange", "05_Attack": "attaque"}
IMAGES = {  # image d'origine -> (fichier, côté)
	"African_Elephant_Male_skin_baseColor": ("elephant_afrique_peau.webp", 2048),
	"African_Elephant_Male_skin_normal": ("elephant_afrique_relief.webp", 2048),
	"African_Elephant_Male_skin_metallicRoughness": ("elephant_afrique_rugosite.webp", 1024),
	"Elephant_Eye_baseColor": ("elephant_afrique_oeil.webp", 512),
}

os.makedirs(sortie, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
for o in list(bpy.data.objects):
	bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=entree)


def triangles(o: bpy.types.Object) -> int:
	return sum(len(p.vertices) - 2 for p in o.data.polygons)


# À sa vraie taille : le nœud de Sketchfab ne réduit plus rien, puis le squelette n'a plus de parent.
racine = bpy.data.objects["Sketchfab_model"]
racine.scale = (1.0, 1.0, 1.0)
bpy.context.view_layer.update()
squelette = next(o for o in bpy.data.objects if o.type == "ARMATURE")
monde = squelette.matrix_world.copy()
squelette.parent = None
squelette.matrix_world = monde
for o in list(bpy.data.objects):
	if o.type == "EMPTY":
		bpy.data.objects.remove(o)
assert max(abs(x) for x in (np.array(squelette.matrix_world) - np.eye(4)).ravel()) < 1e-4, "squelette pas à l'identité"
squelette.name = "Squelette"
squelette.data.name = "Squelette"

# Les os : noms courts. Blender réécrit les gestes avec.
for os_ in squelette.data.bones:
	court = re.sub(r"_\d+$", "", os_.name.replace("DEF-", "")).replace(".", "_")
	os_.name = "racine" if "rootJoint" in court else court
for piste in squelette.animation_data.nla_tracks:
	for bout in piste.strips:
		if bout.action.name in GESTES:
			bout.action.name = GESTES[bout.action.name]
			bout.name = bout.action.name
	piste.name = piste.strips[0].action.name
assert all(a.name in GESTES.values() for a in bpy.data.actions), [a.name for a in bpy.data.actions]
for action in bpy.data.actions:
	for courbe in action.fcurves if hasattr(action, "fcurves") else [c for l in action.layers for s in l.strips for b in s.channelbags for c in b.fcurves]:
		nom = re.search(r'pose\.bones\["([^"]+)"\]', courbe.data_path)
		assert nom is None or nom.group(1) in squelette.data.bones, "geste %s : os %s oublié" % (action.name, nom.group(1))

for o in list(bpy.data.objects):
	if o.type == "MESH" and o.parent != squelette:
		bpy.data.objects.remove(o)  # la forme des os pour l'affichage de Blender
mailles = [o for o in bpy.data.objects if o.type == "MESH"]
peau = next(o for o in mailles if o.data.materials and "skin" in o.data.materials[0].name)
yeux = [o for o in mailles if o.data.materials and "Eye" in o.data.materials[0].name]
assert len(mailles) == 3 and len(yeux) == 2, [o.name for o in mailles]
peau.name = peau.data.name = "Elephant"
peau.data.materials[0].name = "peau"
yeux[0].data.materials[0].name = "oeil"
bpy.ops.object.select_all(action="DESELECT")
for o in yeux:
	o.select_set(True)
bpy.context.view_layer.objects.active = yeux[0]
bpy.ops.object.join()
oeil = bpy.context.view_layer.objects.active
oeil.name = oeil.data.name = "Yeux"


def alleger(o: bpy.types.Object, but: int) -> None:
	avant = triangles(o)
	if avant <= but:
		return
	dec = o.modifiers.new("alleger", "DECIMATE")
	dec.ratio = but / avant
	bpy.context.view_layer.objects.active = o
	bpy.ops.object.modifier_move_to_index(modifier="alleger", index=0)  # avant le squelette : la forme au repos
	bpy.ops.object.modifier_apply(modifier="alleger")
	print("ALLEGE %s : %d -> %d triangles" % (o.name, avant, triangles(o)))


# L'ombre : une copie de la peau, très allégée, rentrée sous la peau.
ombre = peau.copy()
ombre.data = peau.data.copy()
ombre.name = ombre.data.name = "Ombre"
bpy.context.scene.collection.objects.link(ombre)
ombre.data.materials.clear()
while ombre.data.uv_layers:
	ombre.data.uv_layers.remove(ombre.data.uv_layers[0])
alleger(peau, voulus)
alleger(oeil, 800)
alleger(ombre, ombre_voulue)
normales = np.zeros(len(ombre.data.vertices) * 3)
ombre.data.vertices.foreach_get("normal", normales)
points = np.zeros(len(ombre.data.vertices) * 3)
ombre.data.vertices.foreach_get("co", points)
ombre.data.vertices.foreach_set("co", points - normales * RENTREE)
ombre.data.update()

# Les images, à part.
for image in bpy.data.images:
	nom = os.path.splitext(image.name)[0]
	fichier, cote = IMAGES[nom]
	source = os.path.join(os.path.dirname(entree), image.filepath.replace("\\", "/").lstrip("/"))
	if not os.path.isfile(source):
		source = bpy.path.abspath(image.filepath)
	Image.MAX_IMAGE_PIXELS = None
	img = Image.open(source).convert("RGB").resize((cote, cote), Image.LANCZOS)
	img.save(os.path.join(sortie, fichier), "WEBP", quality=90, method=6)
	print("IMAGE %s -> %s %d" % (nom, fichier, cote))

glb = os.path.join(sortie, "elephant_afrique.glb")
bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", export_image_format="NONE", export_animations=True,
		export_animation_mode="NLA_TRACKS", export_yup=True)
print("ELEPHANT %s : peau %d, yeux %d, ombre %d triangles ; gestes %s ; %.1f Mo" % (glb, triangles(peau), triangles(oeil),
		triangles(ombre), sorted(GESTES.values()), os.path.getsize(glb) / 1e6))
