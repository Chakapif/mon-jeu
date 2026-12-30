"""Assemble la bête neuve : corps de la base (posé, bouché, ajusté) + tête, crête, défenses et pointes de la Cethiel du jeu.
Le corps prend les couleurs de la peau de Cethiel au même endroit (texture lue au plus proche coin), modulées par le
relief de couleur de la base. Écrit un .blend : « bete » (corps), « tete » (pièces de Cethiel), et la Cethiel du jeu au
repos dans la collection « reference » (cachée au rendu par défaut).

    python3 assembler.py <corps.npz> <cethiel_repos.npz> <os_cethiel.json> <boss_resculpte.glb> <sortie.blend>
"""
import bpy, sys, os, json, numpy as np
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
# la nuque de Cethiel (fin de neck3) suit la tête : sinon un trou derrière le crâne
a3, b3 = np.array(OS["neck3"][0]), np.array(OS["neck3"][1])
t3 = ((CV[CF].mean(1) - a3) @ (b3 - a3)) / ((b3 - a3) @ (b3 - a3))
sel |= (fdom == "neck3") & (t3 > float(os.environ.get("NUQUE", "0.6")))
print("pièces de Cethiel", sel.sum(), "faces")
# pièces de la peau de Cethiel qui dépassent du corps neuf (grandes pointes du dos et de la queue, plaques)
from mathutils.bvhtree import BVHTree
from mathutils import Vector
RV, RF = rs["V"].astype('f8'), rs["F"]
arbre = BVHTree.FromPolygons([tuple(p) for p in RV], [tuple(f) for f in RF])
cen = CV[CF].mean(1); haut = np.zeros(len(CF)); loin = np.full(len(CF), 9.0)
for i in np.flatnonzero(~sel & (CM == 0)):
    r = arbre.find_nearest(Vector(cen[i]), 2.0)
    if r[0] is not None: haut[i] = (cen[i] - np.array(r[0])) @ np.array(r[1]); loin[i] = r[3]
# trous du corps neuf (attache des ailes...) : la peau de Cethiel y est à nu, loin du corps et de côté par rapport à lui
trou = (loin > float(os.environ.get("TROU", "0.15"))) & (np.abs(haut) < 0.5 * loin) & (CM == 0) & ~np.isin(fdom, list(TETE))
if os.environ.get("TROUS_OS"): trou &= np.isin(fdom, os.environ["TROUS_OS"].split(","))
if os.environ.get("PIECES", "relief") == "relief":
    # hauteur de la peau de Cethiel au-dessus d'elle-même lissée : les pointes ressortent, quelle que soit la base
    import scipy.sparse as spc
    # soudure par position : le glTF coupe la peau aux coutures d'UV
    _, soude = np.unique(np.round(CV / 1e-5).astype(np.int64), axis=0, return_inverse=True); soude = soude.ravel()
    CFs = soude[CF]; nc = soude.max() + 1; Ec = np.r_[CFs[:, [0, 1]], CFs[:, [1, 2]], CFs[:, [2, 0]]]
    Ac = spc.csr_matrix((np.ones(len(Ec) * 2), (np.r_[Ec[:, 0], Ec[:, 1]], np.r_[Ec[:, 1], Ec[:, 0]])), (nc, nc))
    Mc = spc.diags(1 / np.maximum(np.asarray(Ac.sum(1)).ravel(), 1)) @ Ac
    Ls = np.zeros((nc, 3)); np.add.at(Ls, soude, CV); Ls /= np.bincount(soude, minlength=nc)[:, None]
    for _ in range(int(os.environ.get("LISSE_CETHIEL", "60"))): Ls = 0.5 * Ls + 0.5 * (Mc @ Ls)
    # la peau lisse de référence : la plus grande pièce de Cethiel (le corps) ; les pointes à part se mesurent contre elle
    from scipy.sparse.csgraph import connected_components as ccc
    _, labc = ccc(Ac, directed=False); grand = labc == np.bincount(labc).argmax()
    fg = grand[CFs].all(1) & (CM == 0)
    print("corps de Cethiel soudé :", grand.sum(), "sommets sur", nc)
    arbre_l = BVHTree.FromPolygons([tuple(p) for p in Ls], [tuple(f) for f in CFs[fg]])
    haut = np.zeros(len(CF))
    for i in np.flatnonzero(CM == 0):
        r = arbre_l.find_nearest(Vector(cen[i]), 3.0)
        if r[0] is not None: haut[i] = (cen[i] - np.array(r[0])) @ np.array(r[1])
    print("relief de Cethiel : hauteur max %.2f, faces > 0.3 : %d" % (haut.max(), (haut > 0.3).sum()))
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
# on ne garde que les vraies pointes : grappes assez grandes et assez hautes (pas les confettis où la base est plus mince)
import scipy.sparse as sp0
from scipy.sparse.csgraph import connected_components as cc0
idx = np.flatnonzero(dep)
if len(idx):
    fv = CF[idx]; nvx = len(CV)
    inc = sp0.csr_matrix((np.ones(fv.size), (np.repeat(np.arange(len(idx)), 3), fv.ravel())), (len(idx), nvx))
    _, lab = cc0(inc @ inc.T, directed=False)
    hmax = np.zeros(lab.max() + 1); np.maximum.at(hmax, lab, haut[idx]); taille = np.bincount(lab)
    bon = (hmax[lab] > float(os.environ.get("HMIN", "0.35"))) & (taille[lab] >= int(os.environ.get("NMIN", "30")))
    dep[idx[~bon]] = False
print("pièces qui dépassent", dep.sum(), "faces ; peau de Cethiel dans les trous", (trou & ~dep).sum(), "faces")
sel = sel | dep | (trou if os.environ.get("TROUS", "1") == "1" else False)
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
V, F, MAT = rs["V"].astype('f8'), rs["F"], rs["MAT"].astype(str)
IMGS = [str(x) for x in rs["images"]] if "images" in rs.files else []
UVb = rs["UV"] if "UV" in rs.files else None
def image_de(mat, sorte):
    return next((x for x in IMGS if os.path.basename(x).startswith(mat + "_" + sorte)), None)
if "COL" in rs.files:
    COL = rs["COL"].copy()
else:  # couleur de la base lue dans sa texture, par coin
    from PIL import Image
    COL = np.ones((len(F), 3, 4), 'f4')
    for m in np.unique(MAT):
        f = image_de(m, "baseColor")
        if not f: continue
        im = np.asarray(Image.open(f).convert("RGB"), 'f4') / 255; h, w = im.shape[:2]; s_ = MAT == m
        uv = UVb[s_].reshape(-1, 2); x = np.clip((uv[:, 0] % 1) * w, 0, w - 1).astype(int); y = np.clip((1 - uv[:, 1] % 1) * h, 0, h - 1).astype(int)
        COL[s_, :, :3] = im[y, x].reshape(-1, 3, 3)
a, b = np.array(OS["neck3"][0]), np.array(OS["neck3"][1]); e = (b - a) / np.linalg.norm(b - a)
tv = CV[np.unique(CF[np.isin(fdom, list(TETE))])]
lim = np.percentile((tv - b) @ e, 2) + float(__import__("os").environ.get("RECOUVRE", "0.25"))
print("coupe du cou à %.2f après la fin de neck3" % lim)
garde = ~(((V[F] - b) @ e) > lim).any(1)
F, COL, MAT = F[garde], COL[garde], MAT[garde]
# couleurs : la peau de Cethiel au plus proche coin, modulée par le grain de la base
coins = V[F].reshape(-1, 3)
cc = CV[CF].reshape(-1, 3); cm = np.repeat(CM, 3); cuv = CUV.reshape(-1, 2)
CORNE = os.environ.get("CORNE", "Horn_and_claw,material04,material03").split(",")
corne = np.repeat(np.isin(MAT, CORNE), 3)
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
if UVb is not None: me.uv_layers.new(name="UV").data.foreach_set("uv", UVb[garde].reshape(-1).astype('f4'))
mats_b = list(np.unique(MAT))
for nom in mats_b:  # une matière par matière de la base : couleur de sommet, relief de la base s'il existe
    m = bpy.data.materials.new("peau_" + nom); m.use_nodes = True; nt = m.node_tree; bs = nt.nodes["Principled BSDF"]
    at = nt.nodes.new("ShaderNodeAttribute"); at.attribute_name = "Col"; nt.links.new(at.outputs[0], bs.inputs["Base Color"])
    bs.inputs["Roughness"].default_value = 0.6
    nor = image_de(nom, "normal") if UVb is not None else None
    if nor and os.environ.get("RELIEF", "1") == "1":
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(nor); t.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(t.outputs[0], nm.inputs["Color"]); nt.links.new(nm.outputs[0], bs.inputs["Normal"])
    me.materials.append(m)
me.polygons.foreach_set("material_index", np.array([mats_b.index(x) for x in MAT], 'i4'))
for p in me.polygons: p.use_smooth = True
ob = bpy.data.objects.new("bete", me); bpy.context.scene.collection.objects.link(ob)
bpy.ops.wm.save_as_mainfile(filepath=out)
print("corps", len(F), "faces ; écrit", out)
