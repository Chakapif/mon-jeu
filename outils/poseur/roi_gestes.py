"""roi_gestes.py : les poses du vieux roi, sur le squelette d'outils/benkei/ossature.py.

    blender -b --factory-startup -P outils/poseur/roi_gestes.py -- roi_os.glb sortie.glb [assise_m 0.5]

Ajoute l'os « epee » (l'épée debout, entre ses mains), corrige ce que les jambes tiraient à tort
(la cape, le pan de tissu du devant, l'épée : ils restent au bassin), puis écrit deux gestes :
  debout   la pose d'origine, mains sur l'épée ;
  assis    sur un siège : l'origine est le dessus de l'assise, les cuisses à plat, les jambes
           pendantes ; l'épée raccourcie juste assez pour que sa pointe touche le sol, « assise_m »
           plus bas (triche : la lame est cachée entre ses genoux, personne ne la mesure).
Mesures en parts de la hauteur, comme mesures_roi.json ; Blender : x sa gauche, -y devant, z haut.
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index("--") + 1:]
entree, sortie = a[0], a[1]
assise = float(a[2]) if len(a) > 2 else 0.5
H = 1.9
CUISSE_AU_SIEGE_M = 0.10  # l'axe des cuisses au-dessus de l'assise
EPEE_HAUT = 0.585  # le milieu des mains, où l'épée pivote
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=entree)
arm = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"][0]
corps = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
for anim in list(bpy.data.actions):
	bpy.data.actions.remove(anim)

# --- L'os de l'épée, vertical, des mains à la pointe.
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
eb = arm.data.edit_bones
epee = eb.new("epee")
epee.head = Vector((0.0, -0.125 * H, EPEE_HAUT * H))
epee.tail = Vector((0.0, -0.125 * H, 0.0))
epee.roll = 0.0
epee.parent = eb["hand.r"]
bpy.ops.object.mode_set(mode="OBJECT")

# --- Les poids : ce que les jambes ne doivent pas emporter.
V = np.array([corps.matrix_world @ v.co for v in corps.data.vertices]) / H
x, y, z = np.abs(V[:, 0]), V[:, 1], V[:, 2]
lame = (z < 0.53) & (((x < 0.035) & (y < -0.095)) | ((x < 0.09) & (y < -0.11) & (z > 0.47)))
cape = (z < 0.55) & ((x > 0.195) | (y > 0.095)) & ~lame
pan = (z < 0.47) & (x < 0.09) & (y < np.where(z > 0.38, -0.07, -0.045)) & ~lame
groupes = {g.name: g for g in corps.vertex_groups}
if "epee" not in groupes:
	groupes["epee"] = corps.vertex_groups.new(name="epee")
for masque, os_ in ((lame, "epee"), (cape, "hips"), (pan, "hips")):
	ids = [int(i) for i in np.nonzero(masque)[0]]
	for g in groupes.values():
		g.remove(ids)
	groupes[os_].add(ids, 1.0, "REPLACE")
	print("POIDS %s : %d sommets à « %s »" % ({"epee": "lame"}.get(os_, "cape et pan"), len(ids), os_))

# --- Les gestes.
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="POSE")


def geste(nom, poser):
	for pb in arm.pose.bones:
		pb.matrix_basis = Matrix.Identity(4)
	bpy.context.view_layer.update()
	poser()
	bpy.context.view_layer.update()
	anim = bpy.data.actions.new(nom)
	arm.animation_data_create()
	arm.animation_data.action = anim
	for img in (1, 2):
		for pb in arm.pose.bones:
			pb.keyframe_insert("location", frame=img)
			pb.keyframe_insert("rotation_quaternion", frame=img)
			pb.keyframe_insert("scale", frame=img)
	piste = arm.animation_data.nla_tracks.new()
	piste.name = nom
	piste.strips.new(nom, 1, anim)
	arm.animation_data.action = None
	print("GESTE", nom)


def placer(pb, matrice):
	pb.matrix = matrice
	bpy.context.view_layer.update()


def assis():
	p = arm.pose.bones
	jambe = p["upperleg.l"].bone.head_local.z
	descente = jambe - CUISSE_AU_SIEGE_M
	placer(p["hips"], Matrix.Translation((0, 0, -descente)) @ p["hips"].bone.matrix_local)
	for c in (".l", ".r"):
		cuisse = p["upperleg" + c]
		hanche = cuisse.head  # déjà descendue avec le bassin
		tourne = Matrix.Translation(hanche) @ Matrix.Rotation(math.radians(-90), 4, "X") @ Matrix.Translation(-hanche)
		placer(cuisse, tourne @ Matrix.Translation((0, 0, -descente)) @ cuisse.bone.matrix_local)
		tibia = p["lowerleg" + c]
		place = tibia.head.copy()
		repos = tibia.bone.matrix_local.copy()
		repos.translation = place
		placer(tibia, repos)
	# La pointe au sol, « assise » sous le siège : l'os de l'épée pointe vers le bas, son y local.
	haut = EPEE_HAUT * H - descente
	p["epee"].scale = (1.0, (haut + assise) / (EPEE_HAUT * H), 1.0)
	print("ASSIS bassin descendu de %.3f m ; épée à %.2f" % (descente, p["epee"].scale[1]))


geste("debout", lambda: None)
geste("assis", assis)
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.export_scene.gltf(filepath=sortie, export_format="GLB", export_image_format="WEBP",
	export_animation_mode="NLA_TRACKS", export_force_sampling=True)
print("FAIT", sortie)
