"""col_enneige.py <dossier des images Poly Haven> : le col enneigé des terres du Nord.

Pose, d'après la maquette choisie en galerie le 29/12 (sujet « lieux », « Le col enneigé ») :
deux parois de roche de chaque côté du passage, des falaises plus loin, des rochers et un tronc
mort, tous couverts de neige sur ce qui regarde le ciel ; de la neige au sol, et de la neige
soufflée par le vent.
    python3 -I outils/mondes/col_enneige.py ~/images
Écrit scenes/mondes/col_enneige.tscn, ses matières (assets/mondes_modeles/roches/*.tres) et, si
elles manquent, les images des roches depuis les scans de Poly Haven (CC0) rangés ainsi :
<dossier>/<scan>/<scan>_diff_1k.jpg et <scan>_nor_gl_1k.jpg (voir assets/mondes_modeles/SOURCES.md).
Les roches sont à leur hauteur sur le relief de la carte (assets/mondes/nord/relief.exr) : à
relancer si le relief change là. Repris des brouillons de chantier-paysages-nord-brouillons.
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

ICI = os.path.dirname(os.path.abspath(__file__))
JEU = os.path.normpath(os.path.join(ICI, "../.."))
sys.path.insert(0, ICI)
from images import lire_relief  # noqa: E402

M = "assets/mondes_modeles/"
R = M + "roches/"
LIEUX = "scripts/bdd/data/mondes/nord/lieux.json"
# Les scans de Poly Haven, pour les images qui manquent ; falaise_* : celles du défilé, déjà là.
SCANS = {"falaise_grise": "coastal_cliff_02", "paroi_strates": "rock_face_02",
	"rochers_1": "rock_moss_set_01", "rochers_2": "rock_moss_set_02", "tronc_mort": "dead_tree_trunk_02"}
IMAGES = {"falaise_fracturee": M + "falaise_fracturee", "falaise_blocs": M + "falaise_blocs"}
# Demi-largeur et demi-profondeur de chaque roche (m), pour trouver le sol sous elle.
DEMI = {"falaise_fracturee": (22.5, 7.3), "paroi_strates": (6.6, 5.2), "falaise_blocs": (11.7, 6.2),
	"falaise_grise": (11.1, 4.3), "rochers_1": (3, 2.5), "rochers_2": (3, 1.2), "tronc_mort": (1.8, .3)}
# Roche, matière, x, z (repère du lieu : le passage va vers -z), enfoncée de (m), rotation (degrés), taille.
ROCHES = [
	("falaise_fracturee", "neige_fracturee", -27, -4, .8, (0, 62, 0), 1.15),
	("falaise_grise", "neige_grise", -15, -47, .8, (0, 35, 0), 1.7),
	("paroi_strates", "neige_strates", 20, -6, .8, (0, -62, 0), 1.5),
	("paroi_strates", "neige_strates", 24, 15, 1.2, (0, -78, 0), 1.25),
	("falaise_blocs", "neige_blocs", 38, -20, .8, (0, -50, 0), 1.4),
	("rochers_1", "neige_rochers_1", -11, 9, .5, (6, 80, 4), 1.5),
	("rochers_2", "neige_rochers_2", 10, 10, .4, (-5, 95, 0), 1.6),
	("rochers_1", "neige_rochers_1", 12, 27, .5, (3, 200, 3), 1.2),
	("tronc_mort", "neige_tronc", 5.2, 17, .05, (0, 35, 4), 1.1),
]
# Matière : roche, teinte, force du grain (0 : aucun).
MATIERES = {"neige_fracturee": ("falaise_fracturee", (.4, .43, .49), .5),
	"neige_strates": ("paroi_strates", (.5, .54, .61), .5), "neige_blocs": ("falaise_blocs", (.5, .54, .61), .5),
	"neige_grise": ("falaise_grise", (.4, .43, .49), .5), "neige_rochers_1": ("rochers_1", (.8, .84, .92), .5),
	"neige_rochers_2": ("rochers_2", (.8, .84, .92), .5), "neige_tronc": ("tronc_mort", (.55, .58, .62), 0.0)}


def images(dossier):
	for roche, scan in SCANS.items():
		for genre, suffixe in (("couleur", "diff"), ("relief", "nor_gl")):
			sortie = "%s%s_%s.webp" % (R, roche, genre)
			if os.path.exists(sortie):
				continue
			source = os.path.join(dossier, scan, "%s_%s_1k.jpg" % (scan, suffixe))
			Image.open(source).convert("RGB").resize((1024, 1024), Image.LANCZOS).save(sortie, quality=84, method=6)
			print("[image]", sortie, os.path.getsize(sortie) // 1024, "Ko")


def moyenne(chemin):
	g = np.asarray(Image.open(chemin).convert("RGB")).astype(float) / 255
	g = np.where(g <= .04045, g / 12.92, ((g + .055) / 1.055) ** 2.4)
	return g.reshape(-1, 3).mean(0)


def matieres():
	moy = moyenne("assets/matieres/roche_sombre.webp")
	v = lambda t: "Vector3(%s)" % ", ".join("%.3g" % x for x in t)
	for nom, (roche, teinte, grain) in MATIERES.items():
		image = IMAGES.get(roche, R + roche)
		e = [("Shader", M + "roche_scan.gdshader"), ("Texture2D", image + "_couleur.webp"),
			("Texture2D", image + "_relief.webp"), ("Texture2D", "assets/matieres/roche_sombre.webp"),
			("Texture2D", "assets/matieres/roche_sombre_relief.webp"), ("Texture2D", "assets/matieres/neige.webp")]
		o = '[gd_resource type="ShaderMaterial" format=3]\n\n'
		o += "".join('[ext_resource type="%s" path="res://%s" id="%d"]\n' % (g, p, i + 1) for i, (g, p) in enumerate(e))
		o += '\n[resource]\nshader = ExtResource("1")\n'
		for k, w in (("couleur", 'ExtResource("2")'), ("relief", 'ExtResource("3")'), ("teinte", v(teinte)),
				("rugosite", 0.92), ("grain", 'ExtResource("4")'), ("grain_relief", 'ExtResource("5")'),
				("grain_moyenne", v(moy)), ("grain_m", 4.0), ("grain_force", grain), ("couche", 'ExtResource("6")'),
				("couche_teinte", v((.95, .98, 1.04))), ("couche_m", 4.0), ("couche_seuil", 0.7), ("couche_douceur", 0.1)):
			o += "shader_parameter/%s = %s\n" % (k, w)
		open(R + nom + ".tres", "w").write(o)


def base(rot, t):
	a, b, c = map(math.radians, rot)
	y = np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]])
	x = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
	z = np.array([[math.cos(c), -math.sin(c), 0], [math.sin(c), math.cos(c), 0], [0, 0, 1]])
	return y @ x @ z * t


def hauteurs():
	"""La hauteur du sol de la carte du Nord en (x, z), lue dans son relief."""
	monde = json.load(open("scripts/bdd/data/mondes/nord/monde.json"))["terrain"]
	h = lire_relief("assets/mondes/nord/relief.exr")
	x0, z0, pas = monde["centre"][0] - monde["cote_m"] / 2, monde["centre"][1] - monde["cote_m"] / 2, monde["pas_m"]
	def H(x, z):
		i, j = (z - z0) / pas, (x - x0) / pas
		a, b = int(i), int(j)
		u, w = i - a, j - b
		return float(h[a, b] * (1 - u) * (1 - w) + h[a + 1, b] * u * (1 - w) + h[a, b + 1] * (1 - u) * w + h[a + 1, b + 1] * u * w)
	return H


def scene(lieu):
	H = hauteurs()
	t = math.radians(lieu["cap_deg"])
	def monde_xz(x, z):  # comme Godot : rotation_degrees.y = cap
		return lieu["x"] + x * math.cos(t) + z * math.sin(t), lieu["z"] - x * math.sin(t) + z * math.cos(t)
	y0 = H(lieu["x"], lieu["z"])
	fichiers = sorted({r[0] for r in ROCHES})
	mats = sorted({r[1] for r in ROCHES})
	o = "[gd_scene format=3]\n\n"
	o += '[ext_resource type="Script" path="res://scripts/monde/col_enneige.gd" id="script"]\n'
	o += '[ext_resource type="Shader" path="res://%spoudre_de_neige.gdshader" id="poudre"]\n' % M
	o += '[ext_resource type="Texture2D" path="res://assets/matieres/neige.webp" id="neige"]\n'
	for i, n in enumerate(fichiers):
		o += '[ext_resource type="PackedScene" path="res://%s%s.glb" id="r%d"]\n' % (R, n, i)
	for i, n in enumerate(mats):
		o += '[ext_resource type="Material" path="res://%s%s.tres" id="m%d"]\n' % (R, n, i)
	o += '''
[sub_resource type="StandardMaterial3D" id="Neige"]
transparency = 1
vertex_color_use_as_albedo = true
albedo_color = Color(0.86, 0.9, 0.97, 1)
albedo_texture = ExtResource("neige")
roughness = 0.85
uv1_scale = Vector3(0.25, 0.25, 0.25)
uv1_triplanar = true
uv1_world_triplanar = true

[sub_resource type="ShaderMaterial" id="Trait"]
shader = ExtResource("poudre")

[sub_resource type="QuadMesh" id="Flocon"]
material = SubResource("Trait")
size = Vector2(0.34, 0.012)

[sub_resource type="ParticleProcessMaterial" id="Vent"]
emission_shape = 3
emission_box_extents = Vector3(16, 3.5, 30)
direction = Vector3(1, -0.08, 0.25)
spread = 7.0
initial_velocity_min = 7.0
initial_velocity_max = 13.0
gravity = Vector3(0, -0.5, 0)
turbulence_enabled = true
turbulence_noise_strength = 1.2
turbulence_noise_scale = 3.0
scale_min = 0.5
scale_max = 1.5

[node name="ColEnneige" type="Node3D"]
script = ExtResource("script")
neige = SubResource("Neige")

'''
	fin = ""
	ids = {n: "r%d" % i for i, n in enumerate(fichiers)}
	ids.update({"m" + n: "m%d" % i for i, n in enumerate(mats)})
	for i, (r, m, x, z, bas, rot, taille) in enumerate(ROCHES):
		b = base(rot, taille)
		a, c = DEMI[r]
		coins = [monde_xz(x + (b @ [u, 0, w])[0], z + (b @ [u, 0, w])[2]) for u in (-a, -a / 2, 0, a / 2, a) for w in (-c, 0, c)]
		sol = [H(*q) for q in coins]
		y = (min(sol) if r.startswith(("fal", "par")) else float(np.median(sol))) - y0 - bas
		n = "Roche%d" % (i + 1)
		o += '[node name="%s" parent="." instance=ExtResource("%s")]\n' % (n, ids[r])
		o += "transform = Transform3D(%s, %.2f, %.2f, %.2f)\n\n" % (", ".join("%.5g" % v for v in b.ravel()), x, y, z)
		o += '[node name="Roche" parent="%s"]\nmaterial_override = ExtResource("%s")\n\n' % (n, ids["m" + m])
		fin += '[editable path="%s"]\n' % n
		print("[col] %s %s à y %.1f, sol de %.1f à %.1f" % (n, r, y + y0, min(sol), max(sol)))
	o += '''[node name="NeigeAuVent" type="GPUParticles3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 3.5, 2)
cast_shadow = 0
amount = 500
lifetime = 3.0
preprocess = 3.0
visibility_range_end = 120.0
visibility_aabb = AABB(-30, -8, -45, 75, 18, 90)
process_material = SubResource("Vent")
draw_pass_1 = SubResource("Flocon")

'''
	open("scenes/mondes/col_enneige.tscn", "w").write(o + fin)


def main():
	os.chdir(JEU)
	lieu = [l for l in json.load(open(LIEUX)) if l["id"] == "col_enneige"][0]
	images(os.path.expanduser(sys.argv[1]))
	matieres()
	scene(lieu)


if __name__ == "__main__":
	main()
