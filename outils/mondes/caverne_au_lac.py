"""caverne_au_lac.py : la caverne au lac des terres du Nord.

Pose, d'après la maquette choisie en galerie le 29/12 (sujet « nature », « La caverne au lac ») :
une grotte sous le haut plateau, un lac noir dans son creux, une cascade qui tombe d'un puits de
jour, des stalactites, deux colonnes, une torche à l'entrée ; dehors, la bouche encadrée de blocs
enneigés.
    python3 -I outils/mondes/caverne_au_lac.py
À lancer après outils/mondes/col_enneige.py (mêmes roches, mêmes matières). Écrit
assets/mondes_modeles/caverne_au_lac.glb (le sol, la voûte et le flanc de la montagne, qui arrêtent
le héros), ses matières (assets/mondes_modeles/roches/grotte_*.tres) et scenes/mondes/caverne_au_lac.tscn.
Repère : milieu (CX ; CZ), -z vers le nord ; l'entrée est à z = 18, au sud. Le sol du cirque est à
y = 0 ; le sol de la caverne monte à 1,3 m, le lac est dans son creux. Trois peaux : le sol, la
voûte vue du dedans, le flanc de montagne vu du dehors ; les scans les habillent.
Les stalactites, stalagmites et colonnes sont faites ici (sans modèle extérieur) ; la paroi en
écailles est « Mountainside » de Poly Haven (CC0). Repris des brouillons de chantier-paysages-nord-brouillons.
"""
import os
os.chdir(os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")))
import json, math, sys, numpy as np, trimesh
from scipy import ndimage
sys.path.insert(0, "outils/mondes"); from images import lire_relief
M = "assets/mondes_modeles/"; H = np.random.default_rng(7); CX, CZ = -74, -369
f = "scripts/bdd/data/mondes/nord/lieux.json"; s = open(f).read()
if '"caverne_au_lac"' not in s:
    a = '\t{"id": "libre_nord",'; assert s.count(a) == 1
    s = s.replace(a, '\t{"id": "caverne_au_lac", "nom": "La caverne au lac", "genre": "repere", "x": -74, "z": -369, "cap_deg": 0, "scene": "res://scenes/mondes/caverne_au_lac.tscn"},\n' + a); json.loads(s); open(f, "w").write(s)
h = lire_relief("assets/mondes/nord/relief.exr"); Y0 = float(ndimage.map_coordinates(h, [[(CZ + 512) / 2], [(CX + 682) / 2]], order=1)[0])
def terrain(x, z): r = ndimage.map_coordinates(h, [(np.atleast_1d(z) + CZ + 512) / 2, (np.atleast_1d(x) + CX + 682) / 2], order=1, mode="nearest") - Y0; return r if np.ndim(x) else float(r[0])
P_ = lambda z: z * .76 if z < 0 else z  # la salle est moins profonde que sur l'image : la falaise est derrière
def bruit(X, Z, t, g, oct=4):
    r = np.random.default_rng(g); s = 0; a = 1
    for o in range(oct): q = r.standard_normal((96, 96)); p = t / 2 ** o; s = s + a * ndimage.map_coordinates(q, [Z / p + 48, X / p + 48], order=3, mode="wrap"); a *= .5
    return s / 1.6
pas = lambda a, b, v: (lambda u: u * u * (3 - 2 * u))(np.clip((v - a) / (b - a), 0, 1))
def nappe(X, Y, Z, garde, dessus):
    n, m = X.shape; i = np.arange(n * m).reshape(n, m); a, b, c, d = i[:-1, :-1], i[:-1, 1:], i[1:, :-1], i[1:, 1:]; g = garde[:-1, :-1] & garde[:-1, 1:] & garde[1:, :-1] & garde[1:, 1:]
    T = np.concatenate([np.stack([a[g], c[g], b[g]], 1), np.stack([b[g], c[g], d[g]], 1)]); T = T if dessus else T[:, ::-1]
    V = np.stack([X, Y, Z], -1).reshape(-1, 3); u, inv = np.unique(T, return_inverse=True); return V[u], inv.reshape(-1, 3)
def grille(x0, x1, z0, z1, p): x, z = np.arange(x0, x1 + p / 2, p), np.arange(z0, z1 + p / 2, p); return np.meshgrid(x, z)
# largeur de la salle selon la profondeur : couloir à l'entrée (z = 18), salle jusqu'à z = -34
large = lambda z: np.interp(z, [-29, -26, -21, -8, 4, 10, 15, 24], [0.5, 9, 14, 15, 12, 6.5, 4.6, 4.6]); axe = lambda z: 1.4 * np.sin(z * .12)
# --- le sol : berges, creux du lac
X, Z = grille(-21, 21, -31, 25, .6); lac = np.hypot((X - 2.5) / 9.5, (Z + 11.5) / 9) + bruit(X, Z, 7, 3) * .12
Y = 1.3 * pas(20, 9, Z) + bruit(X, Z, 5, 1) * .22 + bruit(X, Z, 1.7, 2) * .06; Y = Y * pas(23, 17, Z) - .12 * pas(18, 23, Z); creux = pas(1.25, .7, lac); Y = Y * (1 - creux) + .12 * creux
SOL = nappe(X, Y, Z, np.abs(X - axe(Z)) < large(Z) + 5, True)
# --- la voûte : demi-ellipse sur la largeur, bosselée
U, Z = np.meshgrid(np.linspace(0, math.pi, 41), np.arange(-30, 17.1, 1.0)); L = large(Z) + 1.4; ht = np.interp(Z, [-30, -26, -15, -3, 6, 12, 17], [1, 9, 15, 14, 10, 6.4, 5.6])
b = 1 + .16 * bruit(U * 9, Z, 6, 11) + .06 * bruit(U * 9, Z, 1.8, 12); VOUTE = nappe(axe(Z) + np.cos(U) * L * b, np.sin(U) ** .8 * ht * b - .4, Z, np.ones_like(Z, bool), True)
n = np.cross(VOUTE[0][VOUTE[1][0][1]] - VOUTE[0][VOUTE[1][0][0]], VOUTE[0][VOUTE[1][0][2]] - VOUTE[0][VOUTE[1][0][0]]); c = VOUTE[0][VOUTE[1][0]].mean(0)
if np.dot(n, np.array([0, 4, c[2]]) - c) < 0: VOUTE = (VOUTE[0], VOUTE[1][:, ::-1])
# --- le flanc du dehors : un éperon qui descend de la falaise du nord
X, Z = grille(-34, 34, -42, 21, 1.0); t = terrain(X, Z); r = np.maximum(np.abs(X - axe(Z)) - large(Z) - 1.5, 0); fr = pas(20.5, 12.5, Z)
Y = (np.interp(Z, [-42, -31, -16, 0, 12, 21], [30, 25, 20, 16.5, 12, 7])) * pas(17, 0, r) ** 1.25 * (.35 + .65 * fr); Y = Y * (1 + .28 * bruit(X, Z, 13, 21) + .1 * bruit(X, Z, 4, 22)) - 1.0
porte = (np.abs(X - axe(Z)) < 4.4) & (Z > 11.5); FLANC = nappe(X, np.maximum(Y, t - 1.5), Z, ~porte & (Y > t - 1.4), True)
def tri(v, t): m = trimesh.Trimesh(v, t, process=False); m.fix_normals = None; return m
S = trimesh.Scene()
for nom, (v, t) in (("Sol", SOL), ("Voute", VOUTE), ("Flanc", FLANC)):
    if nom != "Voute" and trimesh.Trimesh(v, t, process=False).face_normals[:, 1].mean() < 0: t = t[:, ::-1]
    m = trimesh.Trimesh(v, t, process=False); m.visual = trimesh.visual.TextureVisuals(uv=v[:, [0, 2]] / 4); _ = m.vertex_normals; S.add_geometry(m, node_name=nom + "-col", geom_name=nom + "-col"); print("[grotte]", nom, len(t), "triangles")
open(M + "caverne_au_lac.glb", "wb").write(S.export(file_type="glb"))
sol = lambda x, z: float(ndimage.map_coordinates(SOLY, [[(z + 31) / .6], [(x + 21) / .6]], order=1)[0]); Xs, Zs = grille(-21, 21, -31, 25, .6)
l2 = np.hypot((Xs - 2.5) / 9.5, (Zs + 11.5) / 9) + bruit(Xs, Zs, 7, 3) * .12; SOLY = 1.3 * pas(20, 9, Zs) + bruit(Xs, Zs, 5, 1) * .22 + bruit(Xs, Zs, 1.7, 2) * .06; SOLY = SOLY * pas(23, 17, Zs) - .12 * pas(18, 23, Zs); k = pas(1.25, .7, l2); SOLY = SOLY * (1 - k) + .12 * k
# --- matières : la même pierre partout, c'est elle qui faisait défaut aux stalactites
MOY = open(M + "roches/neige_blocs.tres").read().split("grain_moyenne = ")[1].split("\n")[0]
def tres(nom, roche, teinte, force, seuil=2.0, rug=.7, grain_m=4.0, fin=45.0):
    e = [("Shader", M + "roche_scan.gdshader"), ("Texture2D", "assets/matieres/roche_sombre.webp"), ("Texture2D", "assets/matieres/roche_sombre_relief.webp"), ("Texture2D", "assets/matieres/neige.webp")] + ([("Texture2D", M + "roches/%s_couleur.webp" % roche), ("Texture2D", M + "roches/%s_relief.webp" % roche)] if roche else [])
    o = "[gd_resource type=\"ShaderMaterial\" format=3]\n\n" + "".join('[ext_resource type="%s" path="res://%s" id="%d"]\n' % (g, p, i + 1) for i, (g, p) in enumerate(e)) + "\n[resource]\nshader = ExtResource(\"1\")\n"
    q = [("teinte", "Vector3(%g, %g, %g)" % teinte), ("rugosite", rug), ("grain", 'ExtResource("2")'), ("grain_relief", 'ExtResource("3")'), ("grain_moyenne", MOY), ("grain_m", grain_m), ("grain_force", force), ("grain_fin_m", fin), ("couche", 'ExtResource("4")'), ("couche_teinte", "Vector3(0.95, 0.98, 1.04)"), ("couche_m", 4.0), ("couche_seuil", seuil), ("couche_douceur", 0.1)] + ([("couleur", 'ExtResource("5")'), ("relief", 'ExtResource("6")')] if roche else [])
    open(M + "roches/%s.tres" % nom, "w").write(o + "".join("shader_parameter/%s = %s\n" % x for x in q))
P = (.6, .57, .54)
tres("grotte_ecailles", "paroi_ecailles", P, .6); tres("grotte_strates", "paroi_strates", (.5, .48, .46), .6); tres("grotte_rochers_1", "rochers_1", (.5, .47, .45), .6); tres("grotte_rochers_2", "rochers_2", (.5, .47, .45), .6); tres("grotte_fracturee", "falaise_fracturee", (.55, .54, .53), .6)
tres("grotte_pierre", None, (.085, .08, .076), 1.0, rug=.6, fin=300.0); tres("grotte_flanc", None, (.15, .16, .185), 1.0, seuil=.72, rug=.92, grain_m=9.0, fin=900.0)
# --- la scène
def base(rot, t):
    a, b, c = map(math.radians, rot); y = np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]]); x = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]]); z = np.array([[math.cos(c), -math.sin(c), 0], [math.sin(c), math.cos(c), 0], [0, 0, 1]]); return y @ x @ z * np.array(t if isinstance(t, (list, tuple)) else [t] * 3)
E_, S_, R1, R2, F_ = "paroi_ecailles", "paroi_strates", "rochers_1", "rochers_2", "falaise_fracturee"
R = [(E_, "grotte_ecailles", -15, -.8, -4, (0, 84, 0), .82), (E_, "grotte_ecailles", -15.5, -.8, -22, (0, 74, 0), .85), (E_, "grotte_ecailles", 16, -.8, -4, (0, -84, 0), .82), (E_, "grotte_ecailles", 16.5, -.8, -22, (0, -72, 0), .85),
     (E_, "grotte_ecailles", -7, -.8, -34, (0, 14, 0), .8), (E_, "grotte_ecailles", 9, -.8, -35, (0, -12, 0), .8), (S_, "grotte_strates", -8.5, 11.5, 3, (72, 20, 0), 1.0), (E_, "grotte_ecailles", 4, 14.5, -8, (90, 20, 0), .8), (E_, "grotte_ecailles", -7, 14.2, -18, (90, -15, 0), .85), (E_, "grotte_ecailles", 8, 15, -26, (90, 8, 0), .85),
     (R1, "grotte_rochers_1", -8, None, 1, (4, 70, 3), 1.3), (R2, "grotte_rochers_2", 9.5, None, 1, (-4, 100, 0), 1.5), (R1, "grotte_rochers_1", 5, None, -24, (0, 15, 0), 1.2), (R2, "grotte_rochers_2", -10, None, -20, (0, 60, 0), 1.3)]
R = [(a, b, x, y, P_(z), q, t) for a, b, x, y, z, q, t in R]
# stalactites : groupes de tailles très différentes, jamais alignés, la racine noyée dans la voûte
for i, (x, z) in enumerate(((-9, -3), (-5.5, -9), (-1.5, -5), (5.5, -3), (9.5, -9), (1, -13), (-9.5, -16), (6.5, -18), (-4, -23), (10.5, -24), (2.5, -28), (-7, -29))):
    z = P_(z); y = float(np.interp(z, [-26, -15, -3, 6], [9, 14.5, 13.5, 9.5])) * math.sqrt(max(.1, 1 - (x / 17) ** 2)); g = H.uniform(.8, 1.7); lo = g * H.choice([.8, 1.2, 1.9, 2.8], p=[.25, .35, .25, .15]); R.append(("stalactites", "grotte_pierre", x, y - 2.3 * lo + .9 + .3 * lo, z, (H.uniform(-4, 4), H.uniform(0, 360), H.uniform(-4, 4)), (g, lo, g)))
for x, z, g, lo in ((-8.8, -9.5, 1.2, 1.7), (9.8, -13, 1.5, 2.4), (4.5, -26.5, 1.1, 1.0), (-7.5, -24, 1.3, 1.6), (11, -3.5, .9, 1.1)): z = P_(z); R.append(("stalagmites", "grotte_pierre", x, sol(x, z) - .25, z, (0, H.uniform(0, 360), 0), (g, lo, g)))
R += [("colonne", "grotte_pierre", -11.3, -.2, -10, (0, 40, 3), (2.7, 2.9, 2.4)), ("colonne", "grotte_pierre", 9.6, -.3, -21.5, (0, 140, -4), (1.3, 3.1, 1.5))]
# dehors : la bouche, encadrée de blocs enneigés
R += [(F_, "neige_fracturee", -18, None, 12, (0, -20, 0), .55), (F_, "neige_fracturee", 18, None, 12, (0, 20, 0), .55), (S_, "neige_strates", 1.2, 5.6, 13.6, (0, 4, 90), .75), (R1, "neige_rochers_1", -8, None, 22, (3, 40, 3), 1.2), (R2, "neige_rochers_2", 8.5, None, 23, (3, 130, 3), 1.3)]
fich, mats = sorted({r[0] for r in R}), sorted({r[1] for r in R}); e = '[ext_resource type="PackedScene" path="res://%scaverne_au_lac.glb" id="g"]\n[ext_resource type="Shader" path="res://%seau_de_grotte.gdshader" id="eau"]\n[ext_resource type="Shader" path="res://%schute_d_eau.gdshader" id="chute"]\n' % (M, M, M)
for n in mats + ["grotte_pierre", "grotte_flanc"]:
    if 'id="m_%s"' % n not in e: e += '[ext_resource type="Material" path="res://%sroches/%s.tres" id="m_%s"]\n' % (M, n, n)
e += "".join('[ext_resource type="PackedScene" path="res://%sroches/%s.glb" id="r_%s"]\n' % (M, n, n) for n in fich)
o = "[gd_scene format=3]\n\n" + e + '''
[sub_resource type="FastNoiseLite" id="Rides"]
frequency = 0.02
fractal_octaves = 4

[sub_resource type="NoiseTexture2D" id="Ondes"]
seamless = true
as_normal_map = true
bump_strength = 6.0
width = 256
height = 256
noise = SubResource("Rides")

[sub_resource type="ShaderMaterial" id="Eau"]
shader = ExtResource("eau")
shader_parameter/ondes = SubResource("Ondes")

[sub_resource type="PlaneMesh" id="Lac"]
material = SubResource("Eau")
size = Vector2(26, 24)

[sub_resource type="ShaderMaterial" id="Chute"]
shader = ExtResource("chute")
shader_parameter/bruit = SubResource("Ondes")

[sub_resource type="QuadMesh" id="Voile"]
material = SubResource("Chute")
size = Vector2(3.4, 14)

[node name="CaverneAuLac" type="Node3D"]

[node name="Peaux" parent="." instance=ExtResource("g")]

''' + "".join('[node name="%s" parent="Peaux"]\nmaterial_override = ExtResource("m_%s")\n\n' % (n, m) for n, m in ((("Sol", "grotte_pierre"), ("Voute", "grotte_pierre"), ("Flanc", "grotte_flanc")))); fin = '[editable path="Peaux"]\n'
for i, (r, m, x, y, z, rot, t) in enumerate(R):
    b = base(rot, t)
    if y is None: y = (float(terrain(x, z)) if m.startswith("neige") else sol(x, z)) - (1.0 if r == F_ else .35)
    n = "Roche%d" % (i + 1); o += '[node name="%s" parent="." instance=ExtResource("r_%s")]\ntransform = Transform3D(%s, %.2f, %.2f, %.2f)\n\n[node name="Roche" parent="%s"]\nmaterial_override = ExtResource("m_%s")\n\n' % (n, r, ", ".join("%.5g" % v for v in b.ravel()), x, y, z, n, m); fin += '[editable path="%s"]\n' % n
o += '[node name="Lac" type="MeshInstance3D" parent="."]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 2.5, 0.72, -11.5)\ncast_shadow = 0\nmesh = SubResource("Lac")\n\n'
o += '[node name="Cascade" type="MeshInstance3D" parent="."]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 2.4, 7.5, -18.5)\ncast_shadow = 0\nmesh = SubResource("Voile")\n\n'
for n, x, y, z, c, po, en in (("Torche", -5.5, 3.6, 8, "1, 0.56, 0.24", 13, 3.5), ("Puits", 2.5, 11, -16, "0.62, 0.82, 1", 24, 7), ("Fond", 1, 4, -22, "0.45, 0.72, 0.95", 17, 3), ("Salle", 1.5, 6.5, -6, "0.55, 0.7, 0.86", 20, 2)): o += '[node name="%s" type="OmniLight3D" parent="."]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %g, %g, %g)\nlight_color = Color(%s, 1)\nlight_energy = %g\nomni_range = %g\ndistance_fade_enabled = true\ndistance_fade_begin = 70.0\ndistance_fade_length = 20.0\n\n' % (n, x, y, z, c, en, po)
open("scenes/mondes/caverne_au_lac.tscn", "w").write(o + fin); print("[grotte] scène :", len(R), "roches ; sol à l'entrée %.2f, au milieu %.2f" % (sol(axe(18), 18), sol(-6, 2)))
