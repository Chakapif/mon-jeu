"""Refait assets/creatures/gobelin_voleur/gobelin_voleur.glb.

Départ : « Goblin » de C. Anastasiadis (bagatir), CC-BY 4.0,
https://sketchfab.com/3d-models/goblin-be36443ae66e487aaca4f84c014bff5a
(pris dans Objaverse). Ce qui change : épaulettes retirées, taille en mètres, peau
grise et sale, cuir brun à la place du rouge, gestes triés et renommés, triangles et images réduits.

    python3 fabriquer.py depart.glb arrivee.glb      (demande les modules bpy, numpy et PIL)
"""
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from PIL import Image, ImageFilter

DEPART, ARRIVEE = sys.argv[1:3]
HAUTEUR = 1.35  # mètres, oreilles comprises
RETIRES = ("Shoulder_Armor",)
GESTES = {"Idle": "repos", "Crouch Idle": "guet", "Run": "course", "Attack One Handed": "vol",
          "Death": "mort", "Jump": "saut"}
COTE = 1024
COTE_PETIT = 512   # brassard et ceinture
ALLEGE = {"Goblin": 0.62, "Material.003": 0.6, "Belt": 0.5}  # part des triangles gardée


def courbes(action):
    for couche in action.layers:
        for bande in couche.strips:
            for sac in bande.channelbags:
                yield from sac.fcurves


def bruit(taille, graine, grain):
    """Taches douces, entre 0 et 1."""
    hasard = np.random.default_rng(graine)
    total = np.zeros((taille, taille), np.float32)
    for n, poids in ((grain, 1.0), (grain * 3, 0.6), (grain * 9, 0.35)):
        petit = Image.fromarray((hasard.random((n, n)) * 255).astype(np.uint8))
        total += poids * np.asarray(petit.resize((taille, taille), Image.BICUBIC), np.float32) / 255
    return (total - total.min()) / (total.max() - total.min())


def teinter(image, sombre, clair, garde, saleté, graine, cote):
    """L'image en nuances de sombre à clair ; [garde] de sa couleur d'origine reste."""
    lu = np.asarray(image.convert("RGB").resize((cote, cote), Image.LANCZOS), np.float32) / 255
    gris = lu @ np.array([0.3, 0.59, 0.11], np.float32)
    bas, haut = np.percentile(gris, (2, 98))
    part = np.clip((gris - bas) / max(haut - bas, 1e-3), 0, 1)[..., None]
    neuf = np.array(sombre) * (1 - part) + np.array(clair) * part
    neuf = neuf * (1 - garde) + lu * garde
    neuf *= 1 - saleté * np.clip(bruit(cote, graine, 7) * 1.6 - 0.5, 0, 1)[..., None]
    return Image.fromarray((np.clip(neuf, 0, 1) * 255).astype(np.uint8))


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=DEPART)
scene = bpy.context.scene
squelette = next(o for o in scene.objects if o.type == "ARMATURE")

for o in list(scene.objects):
    if o.type == "MESH" and (not o.modifiers or o.data.materials[0].name.startswith(RETIRES)):
        bpy.data.objects.remove(o)

# --- Les gestes ---------------------------------------------------------------------
for action in list(bpy.data.actions):
    nom = GESTES.get(action.name.split("|")[-1])
    if nom is None:
        bpy.data.actions.remove(action)
    else:
        action.name = nom


def fixer(action, sac, chemin, os_, valeurs):
    """Une valeur constante pour ce que ce geste ne dit pas : sinon, à l'export, l'os
    reprend la position du modèle au repos, où ce gobelin est couché."""
    for i, valeur in enumerate(valeurs):
        voie = 'pose.bones["%s"].%s' % (os_.name, chemin)
        if sac.fcurves.find(voie, index=i) is None:
            sac.fcurves.new(voie, index=i).keyframe_points.insert(action.frame_range[0], valeur)
            poses.append((action.name, os_.name, chemin))


poses = []
for action in bpy.data.actions:
    sac = action.layers[0].strips[0].channelbags[0]
    for os_ in squelette.pose.bones:
        fixer(action, sac, "location", os_, os_.location)
        fixer(action, sac, "rotation_quaternion", os_, os_.rotation_quaternion)
print("FIXES", len(poses), sorted({(a, o) for a, o, _ in poses if "Hips" in o}))

# --- Moins de triangles : il est petit à l'écran, et court vite --------------------------
for o in [o for o in scene.objects if o.type == "MESH"]:
    allege = o.modifiers.new("allege", "DECIMATE")
    allege.ratio = ALLEGE[o.data.materials[0].name]
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_move_to_index(modifier="allege", index=0)
    bpy.ops.object.modifier_apply(modifier="allege")

# --- La taille : tout en mètres, sans échelle cachée (le sac s'accroche à un os) ------
for piste in squelette.animation_data.nla_tracks:
    piste.mute = True
squelette.animation_data.action = bpy.data.actions["repos"]
squelette.animation_data.action_slot = bpy.data.actions["repos"].slots[0]
scene.frame_set(int(bpy.data.actions["repos"].frame_range[0]))
bpy.context.view_layer.update()
corps = [o for o in scene.objects if o.type == "MESH"]
place = squelette.matrix_world.copy()
# Mesuré debout, au repos : couché, le modèle de départ n'a pas la bonne hauteur.
graphe = bpy.context.evaluated_depsgraph_get()
hauts = [(o.matrix_world @ s.co).z for o in (c.evaluated_get(graphe) for c in corps) for s in o.data.vertices]
facteur = HAUTEUR / (max(hauts) - min(hauts))
echelle = place.to_scale().x * facteur
for o in corps:
    monde = o.matrix_world.copy()
    o.parent = None
    o.matrix_world = monde
squelette.animation_data.action = None
for os_ in squelette.pose.bones:
    os_.matrix_basis.identity()
squelette.parent = None
squelette.matrix_world = place
for o in [squelette] + corps:
    o.scale = o.scale * facteur
    o.location = (o.location - place.translation) * facteur
bpy.ops.object.select_all(action="DESELECT")
for o in [squelette] + corps:
    o.select_set(True)
bpy.context.view_layer.objects.active = squelette
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for action in bpy.data.actions:
    for courbe in courbes(action):
        if courbe.data_path.endswith(".location"):
            for point in courbe.keyframe_points:
                for poignee in (point.co, point.handle_left, point.handle_right):
                    poignee[1] *= echelle
for o in corps:
    o.parent = squelette
for o in list(scene.objects):
    if o.type == "EMPTY":
        bpy.data.objects.remove(o)

# --- Les matières ---------------------------------------------------------------------
dossier = tempfile.mkdtemp()
TEINTES = {
    # sombre, clair, part d'origine, saleté, rugosité
    "Goblin": ((0.055, 0.060, 0.045), (0.36, 0.35, 0.27), 0.16, 0.55, 0.78),
    "Material.003": ((0.045, 0.032, 0.022), (0.25, 0.18, 0.12), 0.05, 0.5, 0.88),
    "Belt": ((0.040, 0.030, 0.022), (0.24, 0.18, 0.13), 0.05, 0.5, 0.88),
}


def image_vers(noeud):
    """L'image branchée en amont de ce nœud."""
    a_voir = [noeud]
    while a_voir:
        n = a_voir.pop()
        if n.type == "TEX_IMAGE":
            return n.image
        a_voir += [lien.from_node for entree in n.inputs for lien in entree.links]


def lire(image):
    fichier = os.path.join(dossier, "lu_%s.png" % abs(hash(image.name)))
    image.filepath_raw = fichier
    image.file_format = "PNG"
    image.save()
    return Image.open(fichier)


for rang, (nom, (sombre, clair, garde, sale, rugueux)) in enumerate(TEINTES.items()):
    matiere = bpy.data.materials[nom]
    noeuds = matiere.node_tree.nodes
    relief = next((image_vers(n) for n in noeuds if n.type == "NORMAL_MAP"), None)
    couleur = next(i for i in (n.image for n in noeuds if n.type == "TEX_IMAGE") if i != relief
                   and "ccl" not in i.name.lower())
    cote = COTE if nom == "Goblin" else COTE_PETIT
    peinte = teinter(lire(couleur), sombre, clair, garde, sale, rang + 3, cote)
    fichiers = [os.path.join(dossier, "%d_couleur.jpg" % rang), os.path.join(dossier, "%d_relief.jpg" % rang)]
    peinte.save(fichiers[0], quality=90)
    if relief:
        lire(relief).convert("RGB").resize((cote, cote), Image.LANCZOS).save(fichiers[1], quality=92)
    noeuds.clear()
    sortie = noeuds.new("ShaderNodeOutputMaterial")
    base = noeuds.new("ShaderNodeBsdfPrincipled")
    liens = matiere.node_tree.links
    liens.new(base.outputs[0], sortie.inputs[0])
    base.inputs["Roughness"].default_value = rugueux
    base.inputs["Metallic"].default_value = 0.0
    lue = noeuds.new("ShaderNodeTexImage")
    lue.image = bpy.data.images.load(fichiers[0])
    liens.new(lue.outputs[0], base.inputs["Base Color"])
    if relief:
        bosses = noeuds.new("ShaderNodeTexImage")
        bosses.image = bpy.data.images.load(fichiers[1])
        bosses.image.colorspace_settings.name = "Non-Color"
        carte = noeuds.new("ShaderNodeNormalMap")
        liens.new(bosses.outputs[0], carte.inputs["Color"])
        liens.new(carte.outputs[0], base.inputs["Normal"])
    matiere.name = {"Goblin": "Peau", "Material.003": "Brassard", "Belt": "Ceinture"}[nom]
    matiere.use_backface_culling = nom == "Goblin"

for o, nom in ((squelette, "Squelette"),):
    o.name = nom
    o.data.name = nom
triangles = sum(len(p.vertices) - 2 for o in corps for p in o.data.polygons)
print("TRIANGLES", triangles, "FACTEUR", facteur, "OS", [b.name for b in squelette.data.bones])
os.makedirs(os.path.dirname(ARRIVEE), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=ARRIVEE, export_format="GLB", export_animations=True,
    export_animation_mode="ACTIONS", export_image_format="AUTO", export_skins=True, export_yup=True)
print("ECRIT", ARRIVEE, os.path.getsize(ARRIVEE) // 1024, "Ko")
