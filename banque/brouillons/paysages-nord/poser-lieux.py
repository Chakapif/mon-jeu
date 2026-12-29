"""Pose le col enneigé et le canyon de lave dans une copie de la carte du Nord : relief, lieux, matières, scènes, ruban de lave.
À lancer dans le dossier du jeu. Se relance sans rien doubler."""
import json, math, os, re, subprocess, sys, numpy as np
sys.path.insert(0, "outils/mondes")
D = "scripts/bdd/data/mondes/nord/"; M = "assets/mondes_modeles/"
# --- repères : milieu, cap ; l'axe du lieu va vers -z
class Lieu:
    def __init__(s, x, z, cap): s.x, s.z, s.cap = x, z, cap; t = math.radians(cap); s.f = (-math.sin(t), -math.cos(t)); s.r = (math.cos(t), -math.sin(t))
    def monde(s, x, z): return (s.x + s.r[0] * x - s.f[0] * z, s.z + s.r[1] * x - s.f[1] * z)
COL, CAN = Lieu(-103.5, -300, -16), Lieu(-485.8, 3.0, 106)
pt = lambda l, x, z, *p: [round(v, 1) for v in l.monde(x, z)] + list(p)
COURS = [(11, 62, 4.5), (12, 45, 6.5), (11.4, 23, 7), (12.4, 1, 6.5), (11.6, -21, 7), (12.2, -43, 6.5), (13.5, -62, 6.5), (20, -80, 7), (28, -100, 8)]
# --- relief : une forme par ligne, juste avant la mer
f = D + "relief.json"; s = open(f).read()
if "Canyon de lave" not in s:
    j = lambda d: "\t\t" + json.dumps(d, ensure_ascii=False) + ",\n"
    neuf = j({"_": "Canyon de lave : crête du sud", "forme": "massif", "ligne": [pt(CAN, -22, 52, 7), pt(CAN, -22, 30, 10), pt(CAN, -22, 6, 10), pt(CAN, -22, -10, 6)], "largeur": 16, "taille": 30, "rugosite": 0.3, "graine": 40})
    neuf += j({"_": "Canyon de lave : crête du nord", "forme": "massif", "ligne": [pt(CAN, 39, 52, 6), pt(CAN, 40, 25, 10), pt(CAN, 40, -11, 10), pt(CAN, 40, -46, 9), pt(CAN, 40, -60, 4)], "largeur": 18, "taille": 30, "rugosite": 0.3, "graine": 41})
    neuf += j({"_": "Canyon de lave : le lit de la coulée, au-dessus de l'eau", "forme": "plateau", "ligne": [pt(CAN, x, z) for x, z, _ in COURS[:-1]], "rayon": 3, "fondu": 6, "hauteur": -0.4, "graine": 42, "irregulier": 0.15})
    k = s.index("\t\t{", s.rindex("\n", 0, s.index('"_": "Mer"')) ); s = s[:k] + neuf + s[k:]
    s, n = re.subn(r'("neige": \{[^\n]*?)\s*\}', lambda m: m.group(1) + ', "taches": [%s, {"x": -60, "z": -362, "rayon": 52}]}' % json.dumps({"x": COL.x, "z": COL.z - 6, "rayon": 44}), s, count=1); assert n == 1
    json.loads(s); open(f, "w").write(s)
f = "outils/mondes/fabriquer.py"; s = open(f).read()
if "taches" not in s:
    a = "        rive = ndimage.distance_transform_edt("; assert s.count(a) == 1
    s = s.replace(a, '''            for t in n.get("taches", []):  # la neige descend plus bas qu'ailleurs
                d = np.hypot(self.X - t["x"], self.Z - t["z"]) + self.bruit(18, 74) * 9
                self.neige = np.maximum(self.neige, fondu((t["rayon"] - d) / 14) * fondu((58 - self.pente) / 20))
''' + a); open(f, "w").write(s)
f = "outils/mondes/README.md"; s = open(f).read()
if "taches" not in s:
    a = "depuis `z`)."; assert a in s; s = s.replace(a, "depuis `z`),\n  `taches` [`x`, `z`, `rayon`] : la neige tient là, même plus bas."); open(f, "w").write(s)
f = D + "lieux.json"; s = open(f).read()
if '"canyon_de_lave"' not in s:
    a = '\t{"id": "libre_nord",'; assert s.count(a) == 1
    s = s.replace(a, '\t{"id": "col_enneige", "nom": "Le col enneigé", "genre": "repere", "x": %s, "z": %s, "cap_deg": %s, "rayon_m": 13, "clairiere": 2.0, "discret": true, "scene": "res://scenes/mondes/col_enneige.tscn"},\n' % (COL.x, COL.z, COL.cap)
        + '\t{"id": "canyon_de_lave", "nom": "Le canyon de lave", "genre": "repere", "x": %s, "z": %s, "cap_deg": %s, "rayon_m": 14, "clairiere": 2.0, "discret": true, "scene": "res://scenes/mondes/canyon_de_lave.tscn", "reglages": {"part_de_vie": 0.15, "toutes_les_s": 1.0}},\n' % (CAN.x, CAN.z, CAN.cap) + a)
    json.loads(s); open(f, "w").write(s)
r = subprocess.run([sys.executable, "outils/mondes/fabriquer.py", "nord"], capture_output=True, text=True); print("[relief]", (r.stdout + r.stderr).strip()[-900:])
from images import lire_relief
h = lire_relief("assets/mondes/nord/relief.exr"); X0, Z0 = -682, -512
def H(x, z):
    i, j = (z - Z0) / 2, (x - X0) / 2; a, b = int(i), int(j); u, v = i - a, j - b
    return float(h[a, b] * (1 - u) * (1 - v) + h[a + 1, b] * u * (1 - v) + h[a, b + 1] * (1 - u) * v + h[a + 1, b + 1] * u * v)
# --- matières
def tres(nom, roche, teinte, grain, couche, seuil, teinte_couche, rug=0.92, force=0.6):
    e = [("Shader", M + "roche_scan.gdshader"), ("Texture2D", M + "roches/%s_couleur.webp" % roche), ("Texture2D", M + "roches/%s_relief.webp" % roche), ("Texture2D", "assets/matieres/roche_sombre.webp"), ("Texture2D", "assets/matieres/roche_sombre_relief.webp"), ("Texture2D", couche)]
    v = lambda t: "Vector3(%s)" % ", ".join("%g" % x for x in t)
    o = "[gd_resource type=\"ShaderMaterial\" format=3]\n\n" + "".join('[ext_resource type="%s" path="res://%s" id="%d"]\n' % (g, p, i + 1) for i, (g, p) in enumerate(e)) + "\n[resource]\nshader = ExtResource(\"1\")\n"
    for k, w in (("couleur", 'ExtResource("2")'), ("relief", 'ExtResource("3")'), ("teinte", v(teinte)), ("rugosite", rug), ("grain", 'ExtResource("4")'), ("grain_relief", 'ExtResource("5")'), ("grain_moyenne", v(MOY)), ("grain_m", 4.0), ("grain_force", force), ("couche", 'ExtResource("6")'), ("couche_teinte", v(teinte_couche)), ("couche_m", 4.0), ("couche_seuil", seuil), ("couche_douceur", 0.1)): o += "shader_parameter/%s = %s\n" % (k, w)
    open(M + "roches/%s.tres" % nom, "w").write(o)
from PIL import Image
g = np.asarray(Image.open("assets/matieres/roche_sombre.webp").convert("RGB")).astype(float) / 255; g = np.where(g <= .04045, g / 12.92, ((g + .055) / 1.055) ** 2.4); MOY = g.reshape(-1, 3).mean(0); print("[grain] moyenne", MOY.round(3))
NEIGE, TERRE = "assets/matieres/neige.webp", "assets/matieres/terre.webp"
for n, r, t in (("neige_fracturee", "falaise_fracturee", (.4, .43, .49)), ("neige_strates", "paroi_strates", (.5, .54, .61)), ("neige_blocs", "falaise_blocs", (.5, .54, .61)), ("neige_grise", "falaise_grise", (.4, .43, .49)), ("neige_rochers_1", "rochers_1", (.8, .84, .92)), ("neige_rochers_2", "rochers_2", (.8, .84, .92)), ("neige_tronc", "tronc_mort", (.55, .58, .62))):
    tres(n, r, t, None, NEIGE, .7, (.95, .98, 1.04), force=0.0 if "tronc" in n else .5)
for n, r, t in (("lave_fracturee", "falaise_fracturee", (.29, .302, .283)), ("lave_rochers_1", "rochers_1", (.4, .4, .39)), ("lave_rochers_2", "rochers_2", (.4, .4, .39))): tres(n, r, t, None, TERRE, .86, (.12, .115, .12), force=.65)
# --- scènes : [roche, matière, x, z, enfoncé, (rx, ry, rz), taille]
def base(rot, t):
    a, b, c = map(math.radians, rot); y = np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]]); x = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]]); z = np.array([[math.cos(c), -math.sin(c), 0], [math.sin(c), math.cos(c), 0], [0, 0, 1]]); return y @ x @ z * np.array(t if isinstance(t, (list, tuple)) else [t] * 3)
DEMI = {"falaise_fracturee": (22.5, 7.3), "paroi_strates": (6.6, 5.2), "falaise_blocs": (11.7, 6.2), "falaise_grise": (11.1, 4.3), "rochers_1": (3, 2.5), "rochers_2": (3, 1.2), "tronc_mort": (1.8, .3)}
def scene(nom, lieu, roches, reste_ext="", reste_sub="", reste="", racine=""):
    y0 = H(lieu.x, lieu.z); fich = sorted({r[0] for r in roches}); mats = sorted({r[1] for r in roches}); e = ""; ids = {}
    for i, n in enumerate(fich): ids[n] = "r%d" % i; e += '[ext_resource type="PackedScene" path="res://%sroches/%s.glb" id="r%d"]\n' % (M, n, i)
    for i, n in enumerate(mats): ids["m" + n] = "m%d" % i; e += '[ext_resource type="Material" path="res://%sroches/%s.tres" id="m%d"]\n' % (M, n, i)
    o = "[gd_scene format=3]\n\n" + e + reste_ext + "\n" + reste_sub + '[node name="%s" type="Node3D"]\n%s\n' % ("".join(w.capitalize() for w in nom.split("_")), racine); fin = ""
    for i, (r, m, x, z, bas, rot, t) in enumerate(roches):
        b = base(rot, t); a, c = DEMI[r]; coins = [lieu.monde(x + (b @ [u, 0, w])[0], z + (b @ [u, 0, w])[2]) for u in (-a, -a / 2, 0, a / 2, a) for w in (-c, 0, c)]
        sol = [H(*q) for q in coins]; y = (min(sol) if r.startswith(("fal", "par")) else float(np.median(sol))) - y0 - bas; n = "Roche%d" % (i + 1)
        o += '[node name="%s" parent="." instance=ExtResource("%s")]\ntransform = Transform3D(%s, %.2f, %.2f, %.2f)\n\n[node name="Roche" parent="%s" index="0"]\nmaterial_override = ExtResource("%s")\n\n' % (n, ids[r], ", ".join("%.5g" % v for v in b.ravel()), x, y, z, n, ids["m" + m]); fin += '[editable path="%s"]\n' % n
        print("[%s] %s %s y %.1f, sol de %.1f à %.1f" % (nom, n, r, y + y0, min(sol), max(sol)))
    open("scenes/mondes/%s.tscn" % nom, "w").write(o + reste + fin)
F, S, B, G, R1, R2 = "falaise_fracturee", "paroi_strates", "falaise_blocs", "falaise_grise", "rochers_1", "rochers_2"
flocons = '''[sub_resource type="ShaderMaterial" id="Trait"]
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

'''
scene("col_enneige", COL, [(F, "neige_fracturee", -27, -4, .8, (0, 62, 0), 1.15), (G, "neige_grise", -15, -47, .8, (0, 35, 0), 1.7), (S, "neige_strates", 20, -6, .8, (0, -62, 0), 1.5), (S, "neige_strates", 24, 15, 1.2, (0, -78, 0), 1.25), (B, "neige_blocs", 38, -20, .8, (0, -50, 0), 1.4),
    (R1, "neige_rochers_1", -11, 9, .5, (6, 80, 4), 1.5), (R2, "neige_rochers_2", 10, 10, .4, (-5, 95, 0), 1.6), (R1, "neige_rochers_1", 12, 27, .5, (3, 200, 3), 1.2), ("tronc_mort", "neige_tronc", 5.2, 17, .05, (0, 35, 4), 1.1)],
    '[ext_resource type="Shader" path="res://%spoudre_de_neige.gdshader" id="poudre"]\n' % M, flocons,
    '[node name="NeigeAuVent" type="GPUParticles3D" parent="."]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 3.5, 2)\ncast_shadow = 0\namount = 500\nlifetime = 3.0\npreprocess = 3.0\nvisibility_aabb = AABB(-30, -8, -45, 75, 18, 90)\nprocess_material = SubResource("Vent")\ndraw_pass_1 = SubResource("Flocon")\n\n')
# --- la lave : un ruban qui suit son lit
from fabriquer import courbe
c = courbe([list(p) for p in COURS], 2.0); y0 = H(CAN.x, CAN.z)
fond = np.array([H(*CAN.monde(x, z)) for x, z, _ in c]); haut = np.minimum.accumulate(np.maximum(fond + .75, -.75)); haut = np.convolve(np.pad(haut, 6, mode="edge"), np.ones(13) / 13, "valid")
print("[lave] lit de %.1f à %.1f, surface de %.1f à %.1f" % (fond[0], fond[-1], haut[0], haut[-1]))
sens = np.gradient(c[:, :2], axis=0); sens /= np.linalg.norm(sens, axis=1, keepdims=True); long = np.r_[0, np.cumsum(np.hypot(*np.diff(c[:, :2], axis=0).T))]
P, U, T = [], [], []; K = 9
for i, (x, z, w) in enumerate(c):
    for k in range(K): e = (k / (K - 1) * 2 - 1) * (w + 3); P.append((x - sens[i][1] * e, haut[i] - y0, z + sens[i][0] * e)); U.append((e, long[i]))
for i in range(len(c) - 1):
    for k in range(K - 1): a = i * K + k; T += [(a, a + 1, a + K), (a + 1, a + K + 1, a + K)]
n = np.cross(np.subtract(P[T[0][1]], P[T[0][0]]), np.subtract(P[T[0][2]], P[T[0][0]])); T = T if n[1] < 0 else [(a, c2, b) for a, b, c2 in T]  # Godot : le dessus tourne dans le sens des aiguilles d'une montre
arr = lambda t, v, k: "%s(%s)" % (t, ", ".join(k % x for q in v for x in q))
lave_ext = "".join('[ext_resource type="%s" path="res://%s" id="%s"]\n' % e for e in (("Script", "scripts/monde/coulee_de_lave.gd", "s"), ("Shader", M + "coulee_de_lave.gdshader", "l"), ("Texture2D", M + "roches/lave_couleur.webp", "lc"), ("Texture2D", M + "roches/lave_relief.webp", "lr"), ("Texture2D", M + "roches/lave_hauteur.webp", "lh"), ("ArrayMesh", M + "coulee_de_lave.res", "lm")))
json.dump({"p": [[round(float(v), 3) for v in p] for p in P], "u": [[round(float(v), 3) for v in p] for p in U], "t": T}, open("ruban.json", "w"))
lave_sub = '''[sub_resource type="FastNoiseLite" id="Bruit"]
frequency = 0.02
fractal_octaves = 4

[sub_resource type="NoiseTexture2D" id="Taches"]
seamless = true
width = 256
height = 256
noise = SubResource("Bruit")

[sub_resource type="ShaderMaterial" id="Lave"]
shader = ExtResource("l")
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

'''
q = lambda z: float(np.interp(-z, -c[:, 1], haut)) - y0
suite = '[node name="Coulee" type="MeshInstance3D" parent="."]\ncast_shadow = 0\nmesh = ExtResource("lm")\nmaterial_override = SubResource("Lave")\n\n'
for i, (z, po, en) in enumerate(((42, 26, 4), (18, 30, 6), (-10, 32, 7), (-40, 34, 7))):
    x = float(np.interp(-z, -c[:, 1], c[:, 0])); suite += '[node name="Lueur%d" type="OmniLight3D" parent="."]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %.1f, %.1f, %d)\nlight_color = Color(1, 0.4, 0.13, 1)\nlight_energy = %.1f\nomni_range = %.1f\ndistance_fade_enabled = true\ndistance_fade_begin = 90.0\ndistance_fade_length = 30.0\n\n' % (i + 1, x, q(z) + 3.2, z, en, po)
suite += '[node name="Braises" type="GPUParticles3D" parent="."]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 12, %.1f, 0)\ncast_shadow = 0\namount = 160\nlifetime = 5.0\npreprocess = 5.0\nvisibility_aabb = AABB(-16, -2, -58, 32, 20, 116)\nprocess_material = SubResource("Envol")\ndraw_pass_1 = SubResource("Braise")\n\n' % (q(0) + .3)
pas = c[::4]; pv = "PackedVector4Array(%s)" % ", ".join("%.2f, %.2f, %.2f, %.2f" % (x, haut[min(i * 4, len(c) - 1)] - y0, z, w) for i, (x, z, w) in enumerate(pas))
L = "lave_fracturee"
scene("canyon_de_lave", CAN, [(F, L, -11, 30, .6, (0, 88, 0), .8), (F, L, -11.6, 1, 1.4, (0, 97, 0), (.8, .86, .8)), (F, L, 28.8, 25, .6, (0, -88, 0), 1.0), (F, L, 29.6, -11, 1.4, (0, -97, 0), (.95, 1.05, .95)), (F, L, 29, -46, .8, (0, -86, 0), .95),
    (R1, "lave_rochers_1", -4.9, 16, .3, (3, 70, 3), .9), (R2, "lave_rochers_2", 20.6, 30, .4, (3, 100, 3), 1.7), (R1, "lave_rochers_1", 21, 3, .4, (3, 200, 3), 1.6), (R1, "lave_rochers_1", 20.6, -24, .4, (3, 20, 3), 1.6), (R2, "lave_rochers_2", 12, 60, .3, (3, 10, 3), 2.0), (R1, "lave_rochers_1", 9, 62, .3, (3, 140, 3), 1.8)],
    lave_ext, lave_sub, suite, 'script = ExtResource("s")\ncours = %s\n' % pv)
