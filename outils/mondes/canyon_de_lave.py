"""canyon_de_lave.py : le canyon de lave des terres du Nord.

Pose, d'après la maquette choisie en galerie le 29/12 (sujet « nature », « Le canyon de lave ») :
la route longe une coulée de lave entre deux murs de falaises noires, des rochers brûlés, des
braises qui montent, la lueur rouge de la lave ; au bout, on débouche face à la mer et au volcan.
    python3 -I outils/mondes/canyon_de_lave.py
À lancer après outils/mondes/col_enneige.py (mêmes roches). Écrit scenes/mondes/canyon_de_lave.tscn
et ses matières (assets/mondes_modeles/roches/lave_*.tres). La lave : « Lava001 » d'ambientCG (CC0),
dans assets/mondes_modeles/roches/lave_*.webp. Les roches et la coulée sont à leur hauteur sur le
relief de la carte : à relancer si le relief change là. Repris des brouillons de
chantier-paysages-nord-brouillons ; le relief n'est pas creusé, les falaises font les murs.
"""
import json
import math
import os
import sys

import numpy as np

ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, ICI)
from col_enneige import DEMI, IMAGES, JEU, LIEUX, M, R, base, hauteurs, moyenne  # noqa: E402

# Le lit de la coulée : x, z (repère du lieu, on avance vers -z), demi-largeur.
COURS = [(11, 62, 4.5), (12, 45, 6.5), (11.4, 23, 7), (12.4, 1, 6.5), (11.6, -21, 7), (12.2, -43, 6.5),
	(13.5, -62, 6.5), (20, -80, 7), (28, -100, 8)]
F = "falaise_fracturee"
ROCHES = [
	(F, "lave_fracturee", -11, 30, .6, (0, 88, 0), .8),
	(F, "lave_fracturee", -11.6, 1, 1.4, (0, 97, 0), (.8, .86, .8)),
	(F, "lave_fracturee", 28.8, 25, .6, (0, -88, 0), 1.0),
	(F, "lave_fracturee", 29.6, -11, 1.4, (0, -97, 0), (.95, 1.05, .95)),
	(F, "lave_fracturee", 29, -46, .8, (0, -86, 0), .95),
	("rochers_1", "lave_rochers_1", -4.9, 16, .3, (3, 70, 3), .9),
	("rochers_2", "lave_rochers_2", 20.6, 30, .4, (3, 100, 3), 1.7),
	("rochers_1", "lave_rochers_1", 21, 3, .4, (3, 200, 3), 1.6),
	("rochers_1", "lave_rochers_1", 20.6, -24, .4, (3, 20, 3), 1.6),
	("rochers_2", "lave_rochers_2", 12, 60, .3, (3, 10, 3), 2.0),
	("rochers_1", "lave_rochers_1", 9, 62, .3, (3, 140, 3), 1.8),
]
# Matière : roche, teinte, force du grain ; la couche est la cendre sur ce qui regarde le ciel.
MATIERES = {"lave_fracturee": ("falaise_fracturee", (.29, .302, .283), .65),
	"lave_rochers_1": ("rochers_1", (.4, .4, .39), .65), "lave_rochers_2": ("rochers_2", (.4, .4, .39), .65)}
# Lueurs le long de la coulée : z, portée, énergie.
LUEURS = [(42, 26, 4), (18, 30, 6), (-10, 32, 7), (-40, 34, 7)]


def courbe(points, pas=3.0):
	"""Une ligne souple qui passe par tous les points (comme outils/mondes/fabriquer.py)."""
	p = np.array(points, float)
	p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
	morceaux = []
	for a, b, c, d in zip(p, p[1:], p[2:], p[3:]):
		n = max(2, int(np.hypot(*(c - b)[:2]) / pas))
		t = np.linspace(0, 1, n, endpoint=False)[:, None]
		morceaux.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3))
	return np.vstack(morceaux + [p[-2:-1]])


def matieres():
	moy = moyenne("assets/matieres/roche_sombre.webp")
	v = lambda t: "Vector3(%s)" % ", ".join("%.3g" % x for x in t)
	for nom, (roche, teinte, grain) in MATIERES.items():
		image = IMAGES.get(roche, R + roche)
		e = [("Shader", M + "roche_scan.gdshader"), ("Texture2D", image + "_couleur.webp"),
			("Texture2D", image + "_relief.webp"), ("Texture2D", "assets/matieres/roche_sombre.webp"),
			("Texture2D", "assets/matieres/roche_sombre_relief.webp"), ("Texture2D", "assets/matieres/terre.webp")]
		o = '[gd_resource type="ShaderMaterial" format=3]\n\n'
		o += "".join('[ext_resource type="%s" path="res://%s" id="%d"]\n' % (g, p, i + 1) for i, (g, p) in enumerate(e))
		o += '\n[resource]\nshader = ExtResource("1")\n'
		for k, w in (("couleur", 'ExtResource("2")'), ("relief", 'ExtResource("3")'), ("teinte", v(teinte)),
				("rugosite", 0.92), ("grain", 'ExtResource("4")'), ("grain_relief", 'ExtResource("5")'),
				("grain_moyenne", v(moy)), ("grain_m", 4.0), ("grain_force", grain), ("couche", 'ExtResource("6")'),
				("couche_teinte", v((.12, .115, .12))), ("couche_m", 4.0), ("couche_seuil", 0.86), ("couche_douceur", 0.12)):
			o += "shader_parameter/%s = %s\n" % (k, w)
		open(R + nom + ".tres", "w").write(o)


def scene(lieu):
	H = hauteurs()
	t = math.radians(lieu["cap_deg"])
	monde_xz = lambda x, z: (lieu["x"] + x * math.cos(t) + z * math.sin(t), lieu["z"] - x * math.sin(t) + z * math.cos(t))
	y0 = H(lieu["x"], lieu["z"])
	c = courbe([list(p) for p in COURS], 2.0)
	fond = np.array([H(*monde_xz(x, z)) for x, z, _ in c]) - y0
	cours = ", ".join("%.2f, %.2f, %.2f, %.2f" % (x, f + 0.08, z, w) for (x, z, w), f in zip(c, fond))
	fichiers = sorted({r[0] for r in ROCHES})
	mats = sorted({r[1] for r in ROCHES})
	o = "[gd_scene format=3]\n\n"
	o += '[ext_resource type="Script" path="res://scripts/monde/coulee_de_lave.gd" id="script"]\n'
	o += '[ext_resource type="Shader" path="res://%scoulee_de_lave.gdshader" id="lave"]\n' % M
	for k, n in (("lc", "couleur"), ("lr", "relief"), ("lh", "hauteur")):
		o += '[ext_resource type="Texture2D" path="res://%slave_%s.webp" id="%s"]\n' % (R, n, k)
	for i, n in enumerate(fichiers):
		o += '[ext_resource type="PackedScene" path="res://%s%s.glb" id="r%d"]\n' % (R, n, i)
	for i, n in enumerate(mats):
		o += '[ext_resource type="Material" path="res://%s%s.tres" id="m%d"]\n' % (R, n, i)
	o += '''
[sub_resource type="FastNoiseLite" id="Bruit"]
frequency = 0.02
fractal_octaves = 4

[sub_resource type="NoiseTexture2D" id="Taches"]
seamless = true
width = 256
height = 256
noise = SubResource("Bruit")

[sub_resource type="ShaderMaterial" id="Lave"]
shader = ExtResource("lave")
shader_parameter/croute = ExtResource("lc")
shader_parameter/croute_relief = ExtResource("lr")
shader_parameter/croute_hauteur = ExtResource("lh")
shader_parameter/bruit = SubResource("Taches")

[sub_resource type="Gradient" id="Refroidir"]
colors = PackedColorArray(1, 0.62, 0.2, 1, 0.9, 0.2, 0.04, 0)

[sub_resource type="GradientTexture1D" id="Couleur"]
gradient = SubResource("Refroidir")

[sub_resource type="StandardMaterial3D" id="Point"]
shading_mode = 0
vertex_color_use_as_albedo = true
transparency = 1
blend_mode = 1
billboard_mode = 3
albedo_color = Color(2.4, 1.6, 1, 1)

[sub_resource type="QuadMesh" id="Braise"]
material = SubResource("Point")
size = Vector2(0.07, 0.07)

[sub_resource type="ParticleProcessMaterial" id="Envol"]
emission_shape = 3
emission_box_extents = Vector3(7, 0.3, 48)
direction = Vector3(0, 1, 0)
spread = 35.0
initial_velocity_min = 0.6
initial_velocity_max = 2.2
gravity = Vector3(0, 0.25, 0)
turbulence_enabled = true
turbulence_noise_strength = 1.5
color_ramp = SubResource("Couleur")

[node name="CanyonDeLave" type="Node3D"]
script = ExtResource("script")
cours = PackedVector4Array(%s)
lave = SubResource("Lave")

''' % cours
	fin = ""
	ids = {n: "r%d" % i for i, n in enumerate(fichiers)}
	ids.update({"m" + n: "m%d" % i for i, n in enumerate(mats)})
	for i, (r, m, x, z, bas, rot, taille) in enumerate(ROCHES):
		b = base(rot, np.array(taille if isinstance(taille, tuple) else [taille] * 3))
		a, cc = DEMI[r]
		coins = [monde_xz(x + (b @ [u, 0, w])[0], z + (b @ [u, 0, w])[2]) for u in (-a, -a / 2, 0, a / 2, a) for w in (-cc, 0, cc)]
		sol = [H(*q) for q in coins]
		y = (min(sol) if r.startswith(("fal", "par")) else float(np.median(sol))) - y0 - bas
		n = "Roche%d" % (i + 1)
		o += '[node name="%s" parent="." instance=ExtResource("%s")]\n' % (n, ids[r])
		o += "transform = Transform3D(%s, %.2f, %.2f, %.2f)\n\n" % (", ".join("%.5g" % v for v in b.ravel()), x, y, z)
		o += '[node name="Roche" parent="%s"]\nmaterial_override = ExtResource("%s")\n\n' % (n, ids["m" + m])
		fin += '[editable path="%s"]\n' % n
		print("[canyon] %s %s à y %.1f, sol de %.1f à %.1f" % (n, r, y + y0, min(sol), max(sol)))
	haut = lambda z: float(np.interp(-z, -c[:, 1], fond))
	for i, (z, portee, force) in enumerate(LUEURS):
		x = float(np.interp(-z, -c[:, 1], c[:, 0]))
		o += '[node name="Lueur%d" type="OmniLight3D" parent="."]\n' % (i + 1)
		o += "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %.1f, %.1f, %d)\n" % (x, haut(z) + 3.2, z)
		o += "light_color = Color(1, 0.4, 0.13, 1)\nlight_energy = %.1f\nomni_range = %.1f\n" % (force, portee)
		o += "distance_fade_enabled = true\ndistance_fade_begin = 90.0\ndistance_fade_length = 30.0\n\n"
	o += '''[node name="Braises" type="GPUParticles3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 12, %.1f, 0)
cast_shadow = 0
amount = 160
lifetime = 5.0
preprocess = 5.0
visibility_range_end = 150.0
visibility_aabb = AABB(-16, -2, -58, 32, 20, 116)
process_material = SubResource("Envol")
draw_pass_1 = SubResource("Braise")

''' % (haut(0) + .3)
	open("scenes/mondes/canyon_de_lave.tscn", "w").write(o + fin)


def main():
	os.chdir(JEU)
	lieu = [l for l in json.load(open(LIEUX)) if l["id"] == "canyon_de_lave"][0]
	matieres()
	scene(lieu)


if __name__ == "__main__":
	main()
