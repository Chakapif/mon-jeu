"""trone_de_pierre.py : le trône de pierre de la grande salle, et ses deux tentures, faits ici.

Des blocs de pierre à peine taillés, aux arêtes cassées : une estrade de trois marches, une assise
d'un bloc, un marchepied sous les pieds du vieux roi, deux accoudoirs, un dossier d'une seule dalle
d'environ 3 m au sommet cassé en deux bosses, et deux pierres levées derrière, la gauche plus haute.
Derrière elles, deux tentures usées, plissées, l'ourlet effiloché.
    python3 outils/chateau_nord/trone_de_pierre.py
Pas d'image ici : la pierre est celle des murs de la salle (assets/chateau_nord/pierre_sans_uv.tres,
posée à l'échelle par scenes/chateau_nord/grande_salle.tscn), la toile des tentures est la toile de
jute des étals teinte en rouge sombre (assets/chateau_nord/tenture.tres).
Mètres. Blender : le devant est vers -y (+z de Godot), l'origine au sol, contre le mur du fond.
Les mesures sont reprises dans scenes/chateau_nord/grande_salle.tscn (formes qui arrêtent).
"""
import math
import os
import sys

import bpy
from mathutils import Vector, noise

ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(ICI, "../../assets/chateau_nord/objets/trone_de_pierre.glb")
SORTIE_TENTURES = os.path.join(ICI, "../../assets/chateau_nord/objets/tentures.glb")
MARCHE = 0.15  # hauteur d'une marche
ROI = 1.2  # la taille du vieux roi (data/essai/osric.json, « taille ») : son siège est à sa mesure
MARCHEPIED = 0.163 * ROI
ASSISE = 0.58 * ROI  # l'assise au-dessus de l'estrade : le geste « assis » d'Osric est fait pour elle
# nom : largeur, profondeur, hauteur, centre (x, y, z)
BLOCS = {
	"marche_1": (6.6, 3.0, MARCHE, (0, -1.5, MARCHE * 0.5)),
	"marche_2": (6.3, 2.65, MARCHE, (0, -1.325, MARCHE * 1.5)),
	"marche_3": (5.9, 2.3, MARCHE, (0, -1.15, MARCHE * 2.5)),
	"assise": (1.3, 0.62, ASSISE, (0, -0.86, 3 * MARCHE + ASSISE / 2)),  # peu profonde : ses genoux passent devant
	"accoudoir_g": (0.34, 1.2, 1.0, (-0.77, -1.15, 3 * MARCHE + 0.5)),  # entre eux, 1,20 m : sa cape, sans plus
	"accoudoir_d": (0.34, 1.2, 1.0, (0.77, -1.15, 3 * MARCHE + 0.5)),
	# Ses semelles sont à 0,50 m sous l'assise (le geste « assis », à sa taille) : le marchepied les
	# porte, devant l'assise, sans toucher la pointe de l'épée (à 1,24 m du mur).
	"marchepied": (1.14, 0.72, MARCHEPIED, (0, -1.67, 3 * MARCHE + MARCHEPIED / 2)),
}
# Le dossier : son profil de face (x, z), tiré sur DOSSIER_PROFONDEUR vers l'arrière.
DOSSIER = [(-0.94, 0.45), (0.94, 0.45), (0.94, 3.3), (0.65, 3.55), (0.33, 3.42), (0.0, 3.12),
	(-0.33, 3.42), (-0.65, 3.58), (-0.94, 3.35)]
DOSSIER_Y = (-0.05, -0.55)
# Les pierres levées : largeur, profondeur, hauteur au-dessus de l'estrade, x, tour vers le siège (degrés).
# Celle de droite est plus basse : l'escalier de la salle passe au-dessus.
PIERRES = {"pierre_g": (0.9, 0.7, 3.8, -2.4, 15.0), "pierre_d": (0.85, 0.65, 3.0, 2.4, -15.0)}
BRUT = 0.03    # creux et bosses de la pierre (m)
ECLATS = 0.07  # la plus grande profondeur d'une arête cassée (m)
# Les tentures : x du milieu, largeur, haut (m au-dessus du sol), graine.
TENTURES = {"tenture_g": (-2.4, 1.5, 4.9, 3), "tenture_d": (2.4, 1.5, 3.85, 7)}
TENTURE_BAS = 0.5      # l'ourlet, sur l'estrade
TENTURE_Y = -0.08      # entre le mur et le dos des pierres levées
PLI = 0.27             # la largeur d'un pli (m)


def bloc(nom, largeur, profondeur, hauteur, centre):
	bpy.ops.mesh.primitive_cube_add(size=1, location=centre)
	o = bpy.context.active_object
	o.name = nom
	o.scale = (largeur, profondeur, hauteur)
	bpy.ops.object.transform_apply(scale=True)
	return o


def dossier():
	moitie = len(DOSSIER)
	coins = [(x, DOSSIER_Y[0], z) for x, z in DOSSIER] + [(x, DOSSIER_Y[1], z) for x, z in DOSSIER]
	faces = [list(range(moitie))[::-1], list(range(moitie, 2 * moitie))]
	faces += [[i, (i + 1) % moitie, moitie + (i + 1) % moitie, moitie + i] for i in range(moitie)]
	maillage = bpy.data.meshes.new("dossier")
	maillage.from_pydata(coins, [], faces)
	maillage.update()
	o = bpy.data.objects.new("dossier", maillage)
	bpy.context.scene.collection.objects.link(o)
	bpy.context.view_layer.objects.active = o
	o.select_set(True)
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.mesh.normals_make_consistent(inside=False)
	bpy.ops.object.mode_set(mode="OBJECT")
	return o


def pierre(nom, largeur, profondeur, hauteur, x, tour):
	"""Une pierre levée : un bloc qui s'amincit vers le haut, le sommet cassé de biais, pas taillé."""
	bpy.ops.mesh.primitive_cube_add(size=1)
	o = bpy.context.active_object
	o.name = nom
	coupe = o.modifiers.new("coupe", "SUBSURF")
	coupe.subdivision_type = "SIMPLE"
	coupe.levels = 4
	bpy.ops.object.modifier_apply(modifier="coupe")
	penche = 0.1 if tour > 0 else -0.1  # le sommet tombe du côté du mur
	for v in o.data.vertices:
		t = v.co.z + 0.5
		rx, ry = v.co.x * 2, v.co.y * 2
		serre = 1.0 - 0.22 * t
		v.co.x, v.co.y = v.co.x * serre, v.co.y * serre
		if t > 0.8:
			v.co.z -= (t - 0.8) * (0.35 * (rx * rx + ry * ry) + penche * (1 + rx))
	o.scale = (largeur, profondeur, hauteur + 0.1)
	o.location = (x, -0.5, 3 * MARCHE + (hauteur + 0.1) / 2 - 0.1)
	o.rotation_euler = (0, 0, math.radians(tour))
	bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
	return o


def brut(o, graine):
	if len(o.data.vertices) < 100:
		coupe = o.modifiers.new("coupe", "SUBSURF")
		coupe.subdivision_type = "SIMPLE"
		coupe.levels = 3
		bpy.context.view_layer.objects.active = o
		bpy.ops.object.modifier_apply(modifier="coupe")
	bruit = bpy.data.textures.new("bruit_" + o.name, "CLOUDS")
	bruit.noise_scale = 0.35
	bruit.noise_depth = 2
	creux = o.modifiers.new("creux", "DISPLACE")
	creux.texture = bruit
	creux.strength = BRUT * 2
	creux.mid_level = 0.5
	creux.texture_coords = "GLOBAL"
	bpy.context.view_layer.objects.active = o
	bpy.ops.object.modifier_apply(modifier="creux")
	eclats(o, graine)


def eclats(o, graine):
	"""Les arêtes cassées : près d'une arête (deux faces proches), la pierre rentre vers le milieu,
	plus ou moins selon un bruit, par éclats de 10 à 30 cm."""
	coins = [Vector(c) for c in o.bound_box]
	bas = Vector((min(c.x for c in coins), min(c.y for c in coins), min(c.z for c in coins)))
	haut = Vector((max(c.x for c in coins), max(c.y for c in coins), max(c.z for c in coins)))
	milieu = (bas + haut) / 2
	pres = 0.12
	for v in o.data.vertices:
		bords = sum(1 for i in range(3) if min(v.co[i] - bas[i], haut[i] - v.co[i]) < pres)
		if bords < 2 or v.co.z - bas.z < 0.02:
			continue
		n = noise.noise(v.co * 4.0 + Vector((graine * 7.1, 0, 0)))
		if n <= 0.05:
			continue
		vers = milieu - v.co
		vers.z *= 0.3
		v.co += vers.normalized() * ECLATS * min(1.0, (n - 0.05) * 3.0)


def matiere(nom, couleur):
	"""Une matière sans image : Godot pose la vraie (scenes/chateau_nord/grande_salle.tscn)."""
	m = bpy.data.materials.new(nom)
	m.use_nodes = True
	m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = couleur
	m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
	return m


def tenture(nom, x, largeur, haut, graine):
	"""Une tenture qui pend d'une tringle : des plis verticaux, plus serrés en haut, une toile
	qui ondule un peu, un ourlet effiloché et remonté par endroits."""
	colonnes, rangs = 40, 30
	coins, uv = [], []
	for j in range(rangs + 1):
		v = j / rangs
		for i in range(colonnes + 1):
			u = i / colonnes
			bruit = noise.noise(Vector((u * 5.0, v * 3.0, graine)))
			ampleur = 0.035 + 0.025 * (1.0 - v) + 0.012 * bruit
			px = x + (u - 0.5) * largeur * (0.92 + 0.08 * (1.0 - v)) + 0.03 * bruit * (1.0 - v)
			py = TENTURE_Y + ampleur * math.sin(2 * math.pi * u * largeur / PLI + graine)
			pz = TENTURE_BAS + v * (haut - TENTURE_BAS)
			if j == 0:  # l'ourlet usé
				pz += 0.22 * max(0.0, noise.noise(Vector((u * 9.0, graine, 1.3)))) + 0.03 * abs(bruit)
			elif j == 1:
				pz += 0.1 * max(0.0, noise.noise(Vector((u * 9.0, graine, 1.3))))
			coins.append((px, py, pz))
			uv.append((u * largeur, v * (haut - TENTURE_BAS)))
	faces = []
	for j in range(rangs):
		for i in range(colonnes):
			a = j * (colonnes + 1) + i
			# quelques trous d'usure près du bas
			if j < 4 and noise.noise(Vector((i * 0.9, j * 0.9, graine * 3.0))) > 0.42:
				continue
			faces.append([a, a + 1, a + colonnes + 2, a + colonnes + 1])
	maillage = bpy.data.meshes.new(nom)
	maillage.from_pydata(coins, [], faces)
	maillage.update()
	couche = maillage.uv_layers.new(name="UVMap")
	for poly in maillage.polygons:
		for k in poly.loop_indices:
			couche.data[k].uv = uv[maillage.loops[k].vertex_index]
	o = bpy.data.objects.new(nom, maillage)
	bpy.context.scene.collection.objects.link(o)
	for poly in maillage.polygons:
		poly.use_smooth = True
	return o


def main():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	tous = [bloc(nom, *mesures) for nom, mesures in BLOCS.items()]
	tous.append(dossier())
	tous += [pierre(nom, *mesures) for nom, mesures in PIERRES.items()]
	m = matiere("pierre", (0.35, 0.35, 0.34, 1.0))
	for i, o in enumerate(tous):
		brut(o, i)
		o.data.materials.clear()
		o.data.materials.append(m)
		bpy.ops.object.select_all(action="DESELECT")
		o.select_set(True)
		bpy.context.view_layer.objects.active = o
		bpy.ops.object.mode_set(mode="EDIT")
		bpy.ops.mesh.select_all(action="SELECT")
		bpy.ops.uv.cube_project(cube_size=3.0)
		bpy.ops.object.mode_set(mode="OBJECT")
	bpy.ops.object.select_all(action="SELECT")
	bpy.context.view_layer.objects.active = tous[0]
	bpy.ops.object.join()
	o = bpy.context.active_object
	o.name = o.data.name = "trone_de_pierre"
	avant = sum(len(p.vertices) - 2 for p in o.data.polygons)
	if avant > 8000:
		allege = o.modifiers.new("allege", "DECIMATE")
		allege.ratio = 8000 / avant
		bpy.ops.object.modifier_apply(modifier="allege")
	bpy.ops.object.shade_smooth()
	bpy.ops.export_scene.gltf(filepath=SORTIE, export_format="GLB", export_image_format="JPEG",
		export_jpeg_quality=85, export_animations=False, export_yup=True)
	coins = [o.matrix_world @ Vector(c) for c in o.bound_box]
	print("trone_de_pierre", avant, "->", sum(len(p.vertices) - 2 for p in o.data.polygons), "triangles ;",
		"haut %.2f m, large %.2f m ;" % (max(c.z for c in coins), max(c.x for c in coins) * 2),
		os.path.getsize(SORTIE) // 1024, "Ko", flush=True)
	tentures()


def tentures():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	m = matiere("tenture", (0.23, 0.06, 0.04, 1.0))
	for nom, mesures in TENTURES.items():
		o = tenture(nom, *mesures)
		o.data.materials.append(m)
	bpy.ops.export_scene.gltf(filepath=SORTIE_TENTURES, export_format="GLB", export_animations=False,
		export_yup=True)
	print("tentures", sum(len(o.data.polygons) * 2 for o in bpy.context.scene.objects), "triangles ;",
		os.path.getsize(SORTIE_TENTURES) // 1024, "Ko", flush=True)


if __name__ == "__main__":
	main()
