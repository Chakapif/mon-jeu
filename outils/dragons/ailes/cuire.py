"""Cuisson de la bête neuve sur un maillage de jeu : la peau close (fine, avec les plaques) est réduite à FACES triangles,
dépliée, puis son relief est cuit dans une carte de normales et ses couleurs dans une texture. Les couleurs de la peau
fine viennent des pièces d'origine au plus proche point : le corps de la base (couleurs de Cethiel posées par
assembler.py) et les pointes de Cethiel (sa texture). La tête gardée (« garde ») reste telle quelle, avec ses matériaux.

    [FACES=36000] [TAILLE=2048] [ECH=8] [ECAILLE=0.07] [GRAIN=0.5] python3 cuire.py <plaques.blend> <sortie.blend> [<dossier des textures>]

Sortie : l'objet « jeu » (corps réduit, matériau « cethiel_corps » avec les deux textures cuites) et « garde ».
La peau fine reste dans le fichier, cachée, pour recuire.
"""
import bpy, sys, os, time, numpy as np
from scipy.spatial import cKDTree
t0 = time.time()
bpy.ops.wm.open_mainfile(filepath=sys.argv[1])
out = sys.argv[2]; dossier = sys.argv[3] if len(sys.argv) > 3 else os.path.dirname(os.path.abspath(out))
FACES, TAILLE = int(os.environ.get("FACES", "36000")), int(os.environ.get("TAILLE", "2048"))
sc = bpy.context.scene
def tableau(me, nom, dom="co"):
    a = np.empty(len(me.vertices) * 3); me.vertices.foreach_get(dom, a); return a.reshape(-1, 3)
# 1. couleurs des sources, au coin, avec leur position
pts, cols = [], []
b = bpy.data.objects["bete"]; me = b.data; mw = np.array(b.matrix_world)
V = tableau(me, "co") @ mw[:3, :3].T + mw[:3, 3]
cv = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", cv)
c = np.empty(len(me.loops) * 4, "f4"); me.attributes["Col"].data.foreach_get("color", c)
pts.append(V[cv]); cols.append(c.reshape(-1, 4)[:, :3])
def pixels(im):
    w, h = im.size; p = np.empty(w * h * 4, "f4"); im.pixels.foreach_get(p); return p.reshape(h, w, 4)
t = bpy.data.objects["tete"]; me = t.data; mw = np.array(t.matrix_world)
V = tableau(me, "co") @ mw[:3, :3].T + mw[:3, 3]
cv = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", cv)
uv = np.empty(len(me.loops) * 2); me.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
fm = np.empty(len(me.polygons), int); me.polygons.foreach_get("material_index", fm)
ls = np.empty(len(me.polygons), int); me.polygons.foreach_get("loop_start", ls); lt = np.empty(len(me.polygons), int); me.polygons.foreach_get("loop_total", lt)
lm = np.repeat(fm, lt)
for k, m in enumerate(me.materials):
    im = next(n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image and n.image.name.endswith("_couleur"))
    px = pixels(im); h_, w_ = px.shape[:2]; s = lm == k
    x = np.clip((uv[s, 0] % 1) * w_, 0, w_ - 1).astype(int); y = np.clip((uv[s, 1] % 1) * h_, 0, h_ - 1).astype(int)
    c = px[y, x, :3]
    if im.colorspace_settings.name == "sRGB":   # pixels lus en sRGB, couleur de sommet linéaire
        c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    pts.append(V[cv[s]]); cols.append(c)
pts, cols = np.concatenate(pts), np.concatenate(cols)
arbre = cKDTree(pts)
peau = bpy.data.objects["peau"]; me = peau.data
P = tableau(me, "co")
d, j = arbre.query(P, k=8); w = 1 / np.maximum(d, 1e-3) ** 2
C = (cols[j] * w[:, :, None]).sum(1) / w.sum(1)[:, None]
a = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT"); a.data.foreach_set("color", np.c_[C, np.ones(len(C))].astype("f4").ravel())
mh = bpy.data.materials.new("peau_couleur"); mh.use_nodes = True; nt = mh.node_tree
at = nt.nodes.new("ShaderNodeAttribute"); at.attribute_name = "Col"
nt.links.new(at.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
# grain d'écailles (celui de Cethiel est dans sa carte de normales, pas dans sa forme) : bosselage de Voronoï sur la
# peau fine, cuit avec le reste dans la carte de normales
ECAILLE = float(os.environ.get("ECAILLE", "0.07"))
if ECAILLE > 0:
    tco = nt.nodes.new("ShaderNodeTexCoord"); vo = nt.nodes.new("ShaderNodeTexVoronoi"); vo.feature = "F1"
    vo.inputs["Scale"].default_value = 1 / ECAILLE; vo.inputs["Randomness"].default_value = 0.8
    nt.links.new(tco.outputs["Object"], vo.inputs["Vector"])
    bu = nt.nodes.new("ShaderNodeBump"); bu.inputs["Strength"].default_value = float(os.environ.get("GRAIN", "0.5"))
    bu.inputs["Distance"].default_value = ECAILLE * 0.3
    nt.links.new(vo.outputs["Distance"], bu.inputs["Height"]); nt.links.new(bu.outputs["Normal"], nt.nodes["Principled BSDF"].inputs["Normal"])
me.materials.clear(); me.materials.append(mh)
print("couleurs posées sur la peau fine, %.0f s" % (time.time() - t0))
# 2. maillage de jeu : copie réduite, dépliée
jeu = peau.copy(); jeu.data = peau.data.copy(); jeu.name = jeu.data.name = "jeu"; sc.collection.objects.link(jeu)
dec = jeu.modifiers.new("reduire", "DECIMATE"); dec.ratio = FACES / len(me.polygons)
bpy.context.view_layer.objects.active = jeu
for o in sc.objects: o.select_set(o == jeu)
bpy.ops.object.modifier_apply(modifier="reduire")
jeu.data.validate()   # la réduction laisse quelques faces dégénérées
for p in jeu.data.polygons: p.use_smooth = True
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.003, area_weight=0.0)
bpy.ops.object.mode_set(mode="OBJECT")
print("maillage de jeu", len(jeu.data.polygons), "faces, déplié, %.0f s" % (time.time() - t0))
# 3. cuisson : peau fine -> maillage de jeu
def image(nom, non_couleur):
    im = bpy.data.images.new(nom, TAILLE, TAILLE, alpha=False, float_buffer=False)
    if non_couleur: im.colorspace_settings.name = "Non-Color"
    return im
im_n, im_c = image("cethiel_neuve_normale", True), image("cethiel_neuve_couleur", False)
mj = bpy.data.materials.new("cethiel_corps"); mj.use_nodes = True; nt = mj.node_tree; bs = nt.nodes["Principled BSDF"]
tc = nt.nodes.new("ShaderNodeTexImage"); tc.image = im_c
tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = im_n
nm = nt.nodes.new("ShaderNodeNormalMap")
jeu.data.materials.clear(); jeu.data.materials.append(mj)
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = int(os.environ.get("ECH", "8"))
bk = sc.render.bake; bk.use_selected_to_active = True; bk.cage_extrusion = 0.04; bk.max_ray_distance = 0.2; bk.margin = 6
for o in sc.objects: o.select_set(o in (jeu, peau))
peau.hide_render = False; peau.hide_set(False)
bpy.context.view_layer.objects.active = jeu
for nd in nt.nodes: nd.select = False
tn.select = True; nt.nodes.active = tn; bk.normal_space = "TANGENT"
bpy.ops.object.bake(type="NORMAL")
print("normales cuites, %.0f s" % (time.time() - t0))
tn.select = False; tc.select = True; nt.nodes.active = tc; bk.use_pass_direct = bk.use_pass_indirect = False; bk.use_pass_color = True
bpy.ops.object.bake(type="DIFFUSE")
print("couleurs cuites, %.0f s" % (time.time() - t0))
nt.links.new(tc.outputs["Color"], bs.inputs["Base Color"])
nt.links.new(tn.outputs["Color"], nm.inputs["Color"]); nt.links.new(nm.outputs["Normal"], bs.inputs["Normal"])
bs.inputs["Roughness"].default_value = 0.6
for im in (im_n, im_c):
    im.filepath_raw = os.path.join(dossier, im.name + ".png"); im.file_format = "PNG"; im.save()
peau.hide_render = True
for n in ("bete", "tete"): bpy.data.objects[n].hide_render = True
bpy.ops.wm.save_as_mainfile(filepath=out)
print("écrit", out, "%.0f s" % (time.time() - t0))
