"""Assemble la bête neuve : corps de la base (posé, bouché, ajusté) + tête, crête, défenses et pointes de la Cethiel du jeu.
Le corps prend les couleurs de la peau de Cethiel au même endroit (texture lue au plus proche coin), modulées par le
relief de couleur de la base. Écrit un .blend : « bete » (corps), « tete » (pièces de Cethiel), et la Cethiel du jeu au
repos dans la collection « reference » (cachée au rendu par défaut).

    python3 assembler.py <corps.npz> <cethiel_repos.npz> <os_cethiel.json> <boss_resculpte.glb> <sortie.blend>
"""
import bpy, sys, json, numpy as np
from scipy.spatial import cKDTree
rs, cs, OS, glb, out = np.load(sys.argv[1]), np.load(sys.argv[2]), json.load(open(sys.argv[3])), sys.argv[4], sys.argv[5]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
ref = bpy.data.collections.new("reference"); bpy.context.scene.collection.children.link(ref)
for o in list(bpy.context.scene.collection.objects):
    bpy.context.scene.collection.objects.unlink(o); ref.objects.link(o)
    if o.type == "ARMATURE": o.data.pose_position = "REST"
    if o.name.startswith("Icosphere"): o.hide_render = True
mats = {m.name: m for m in bpy.data.materials}
def pixels(nom):
    im = bpy.data.images[nom]; w, h = im.size; p = np.empty(w * h * 4, 'f4'); im.pixels.foreach_get(p); return p.reshape(h, w, 4)
TEX = [pixels("corps_couleur"), pixels("tete_couleur")]
CV, CF, CM, CUV, CW, noms = cs["V"], cs["F"], cs["M"], cs["UV"], cs["W"], [str(x) for x in cs["noms"]]
dom = np.array(noms)[CW.argmax(1)]
fdom = np.array([max(set(r), key=list(r).count) for r in dom[CF]])
TETE = {"jaw_upper", "jaw_lower", "tongue"}
pieds = np.char.find(fdom.astype(str), "foot") >= 0
sel = np.isin(fdom, list(TETE)) | ((CM == 1) & ~pieds)
print("pièces de Cethiel", sel.sum(), "faces")
# pièces de la peau de Cethiel qui dépassent du corps neuf (grandes pointes du dos et de la queue, plaques)
from mathutils.bvhtree import BVHTree
from mathutils import Vector
RV, RF = rs["V"].astype('f8'), rs["F"]
arbre = BVHTree.FromPolygons([tuple(p) for p in RV], [tuple(f) for f in RF])
cen = CV[CF].mean(1); haut = np.zeros(len(CF))
for i in np.flatnonzero(~sel & (CM == 0)):
    r = arbre.find_nearest(Vector(cen[i]), 2.0)
    if r[0] is not None: haut[i] = (cen[i] - np.array(r[0])) @ np.array(r[1])
seuil = float(__import__("os").environ.get("DEPASSE", "0.12"))
fn = np.cross(CV[CF[:, 1]] - CV[CF[:, 0]], CV[CF[:, 2]] - CV[CF[:, 0]]); fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-9)
# seulement le dessus (dos, crête) et le bout de la queue : les plaques du poitrail restent celles du corps neuf
dessus = (fn[:, 2] > float(__import__("os").environ.get("DESSUS", "0.15"))) | np.isin(fdom, ["tail2", "tail3"])
dep = (haut > seuil) & ~np.isin(fdom, list(TETE)) & dessus
# on étend d'un ou deux rangs pour prendre le pied des pointes
v2f = {}
for i, f in enumerate(CF):
    for v in f: v2f.setdefault(v, []).append(i)
for _ in range(int(__import__("os").environ.get("RANGS", "2"))):
    vv = np.unique(CF[dep]); nb = np.unique(np.concatenate([v2f[v] for v in vv])) if len(vv) else np.array([], int)
    dep[nb[(haut[nb] > 0.0) & (CM[nb] == 0) & dessus[nb]]] = True
print("pièces qui dépassent", dep.sum(), "faces")
sel = sel | dep
# objet « tete »
u, inv = np.unique(CF[sel], return_inverse=True)
me = bpy.data.meshes.new("tete"); Vt = CV[u]; Ft = inv.reshape(-1, 3)
me.vertices.add(len(Vt)); me.vertices.foreach_set("co", Vt.ravel().astype('f4'))
me.loops.add(Ft.size); me.loops.foreach_set("vertex_index", Ft.ravel())
me.polygons.add(len(Ft)); me.polygons.foreach_set("loop_start", np.arange(0, Ft.size, 3)); me.polygons.foreach_set("loop_total", np.full(len(Ft), 3))
me.update(); me.uv_layers.new(name="UV").data.foreach_set("uv", CUV[sel].reshape(-1).astype('f4'))
me.materials.append(mats["corps"]); me.materials.append(mats["tete"]); me.polygons.foreach_set("material_index", CM[sel].astype('i4'))
for p in me.polygons: p.use_smooth = True
ot = bpy.data.objects.new("tete", me); bpy.context.scene.collection.objects.link(ot)
# corps : coupé là où commence la tête de Cethiel
V, F, COL, MAT = rs["V"].astype('f8'), rs["F"], rs["COL"].copy(), rs["MAT"].astype(str)
a, b = np.array(OS["neck3"][0]), np.array(OS["neck3"][1]); e = (b - a) / np.linalg.norm(b - a)
tv = CV[np.unique(CF[np.isin(fdom, list(TETE))])]
lim = np.percentile((tv - b) @ e, 2) + float(__import__("os").environ.get("RECOUVRE", "0.25"))
print("coupe du cou à %.2f après la fin de neck3" % lim)
garde = ~(((V[F] - b) @ e) > lim).any(1)
F, COL, MAT = F[garde], COL[garde], MAT[garde]
# couleurs : la peau de Cethiel au plus proche coin, modulée par le grain de la base
coins = V[F].reshape(-1, 3)
cc = CV[CF].reshape(-1, 3); cm = np.repeat(CM, 3); cuv = CUV.reshape(-1, 2)
corne = np.repeat(np.isin(MAT, ["Horn_and_claw"]), 3)
peau_c = np.repeat(~sel, 3) & (cm == 0)
piece = np.repeat(sel, 3)
out_c = np.zeros((len(coins), 4), 'f4')
for masque, src in ((~corne, peau_c), (corne, piece)):
    idx = np.flatnonzero(src); _, k = cKDTree(cc[idx]).query(coins[masque]); k = idx[k]
    for m in (0, 1):
        s = cm[k] == m; t = TEX[m]; h, w = t.shape[:2]
        x = np.clip((cuv[k[s], 0] % 1) * w, 0, w - 1).astype(int); y = np.clip((cuv[k[s], 1] % 1) * h, 0, h - 1).astype(int)
        tmp = out_c[masque]; tmp[s] = t[y, x]; out_c[masque] = tmp
# moyenne par sommet puis lissage léger : évite le pointillé entre les plaques du ventre
import scipy.sparse as sp
nv = len(V); vi = F.ravel()
somme = np.zeros((nv, 4)); np.add.at(somme, vi, out_c); cpt = np.bincount(vi, minlength=nv)[:, None]
vc = somme / np.maximum(cpt, 1)
A = sp.csr_matrix((np.ones(F.size * 2), (np.r_[F.ravel(), np.roll(F, 1, 1).ravel()], np.r_[np.roll(F, 1, 1).ravel(), F.ravel()])), (nv, nv))
Mlap = sp.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
for _ in range(int(__import__("os").environ.get("LISSE_COUL", "4"))): vc = 0.5 * vc + 0.5 * (Mlap @ vc)
corne_v = np.zeros(nv, bool); corne_v[F[np.isin(MAT, ["Horn_and_claw"])].ravel()] = True
out_c = np.where(corne.reshape(-1, 1), out_c, vc[vi]).astype('f4')
lum = COL.reshape(-1, 4)[:, :3] @ np.array([0.3, 0.59, 0.11])
grain = np.ones(len(lum))
for m in np.unique(MAT):
    s = np.repeat(MAT == m, 3); grain[s] = lum[s] / max(np.median(lum[s]), 1e-4)
grain = np.clip(grain, 0.6, 1.4) ** float(__import__("os").environ.get("GRAIN", "0.6"))
lin = lambda x: np.where(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055) ** 2.4)  # texture en sRGB, couleur de sommet linéaire
out_c[:, :3] = lin(np.clip(out_c[:, :3], 0, 1)) * grain[:, None]; out_c[:, 3] = 1
me = bpy.data.meshes.new("bete")
me.vertices.add(len(V)); me.vertices.foreach_set("co", V.ravel().astype('f4'))
me.loops.add(F.size); me.loops.foreach_set("vertex_index", F.ravel())
me.polygons.add(len(F)); me.polygons.foreach_set("loop_start", np.arange(0, F.size, 3)); me.polygons.foreach_set("loop_total", np.full(len(F), 3))
me.update()
me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER').data.foreach_set("color", out_c.ravel())
m = bpy.data.materials.new("peau"); m.use_nodes = True; nt = m.node_tree; bs = nt.nodes["Principled BSDF"]
at = nt.nodes.new("ShaderNodeAttribute"); at.attribute_name = "Col"; nt.links.new(at.outputs[0], bs.inputs["Base Color"])
bs.inputs["Roughness"].default_value = 0.6
me.materials.append(m)
for p in me.polygons: p.use_smooth = True
ob = bpy.data.objects.new("bete", me); bpy.context.scene.collection.objects.link(ob)
bpy.ops.wm.save_as_mainfile(filepath=out)
print("corps", len(F), "faces ; écrit", out)
