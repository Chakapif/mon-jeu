"""Greffe la bête cuite sur le squelette du jeu : les os et les dix gestes de boss.glb, sans en changer un nom.
Poids : la peau close prend ceux du corps posé (les os de Cethiel qui ont porté chaque sommet de la base lors de la pose,
dans <corps.npz>), au plus proche, puis adoucis le long de la peau ; la tête gardée, faite des faces de Cethiel, reprend
exactement les poids de Cethiel. Quatre os au plus par sommet, comme le jeu.

    [LISSE_POIDS=6] python3 greffer.py <cuit.blend> <corps.npz> <cethiel_repos.npz> <boss.glb> <sortie.blend> [<sortie.glb>]
"""
import bpy, sys, os, numpy as np
import scipy.sparse as sp
from scipy.spatial import cKDTree
cuit, corps, cs, glb, out = sys.argv[1:6]; out_glb = sys.argv[6] if len(sys.argv) > 6 else None
bpy.ops.wm.open_mainfile(filepath=cuit)
sc = bpy.context.scene
garder = {"jeu", "garde"}
for o in list(sc.objects):
    if o.name not in garder: bpy.data.objects.remove(o, do_unlink=True)
for c in list(bpy.data.collections): bpy.data.collections.remove(c)
for a in list(bpy.data.actions): bpy.data.actions.remove(a)   # gestes de la référence : sinon les noms du jeu prennent « .001 »
bpy.ops.import_scene.gltf(filepath=glb)
arm = next(o for o in sc.objects if o.type == "ARMATURE")
for o in list(sc.objects):
    if o.type == "MESH" and o.parent == arm: bpy.data.objects.remove(o, do_unlink=True)   # l'ancienne peau
os_jeu = [b.name for b in arm.data.bones]
def lisser(me, W, n):
    F = np.empty(sum(len(p.vertices) for p in me.polygons), int); me.polygons.foreach_get("vertices", F)
    ls = np.empty(len(me.polygons), int); me.polygons.foreach_get("loop_start", ls)
    lt = np.empty(len(me.polygons), int); me.polygons.foreach_get("loop_total", lt)
    a = F; b = np.empty_like(F)
    for s, t in zip(ls, lt): b[s:s + t] = np.roll(F[s:s + t], -1)
    nv = len(me.vertices); A = sp.csr_matrix((np.ones(len(a) * 2), (np.r_[a, b], np.r_[b, a])), (nv, nv)); A.data[:] = 1
    M = sp.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
    for _ in range(n): W = 0.5 * W + 0.5 * (M @ W)
    return W
def poser(o, W, noms):
    # garde les quatre plus forts, normalise, écrit les groupes
    W = np.where(W >= -np.sort(-W, axis=1)[:, [3]], W, 0); W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
    o.vertex_groups.clear()
    for k, n in enumerate(noms):
        idx = np.flatnonzero(W[:, k] > 1e-4)
        if len(idx) == 0: continue
        g = o.vertex_groups.new(name=n)
        for i in idx: g.add([int(i)], float(W[i, k]), "REPLACE")
    mw = o.matrix_world.copy(); o.parent = arm; o.matrix_world = mw
    m = o.modifiers.new("os", "ARMATURE"); m.object = arm
    print(o.name, len(o.data.vertices), "sommets,", len(o.vertex_groups), "os")
def monde(o):
    V = np.empty(len(o.data.vertices) * 3); o.data.vertices.foreach_get("co", V); V = V.reshape(-1, 3)
    mw = np.array(o.matrix_world); return V @ mw[:3, :3].T + mw[:3, 3]
# 1. peau close : poids du corps posé
r = np.load(corps); noms_r = [str(x) for x in r["noms"]]
col = {n: os_jeu.index(n) for n in set(noms_r) if n in os_jeu}
Wr = np.zeros((len(r["V"]), len(os_jeu)))
for k in range(r["joints"].shape[1]):
    j = r["joints"][:, k]; w = r["wts"][:, k]
    for i_n, n in enumerate(noms_r):
        if n in col: s = j == i_n; np.add.at(Wr[:, col[n]], np.flatnonzero(s), w[s])
jeu = bpy.data.objects["jeu"]; P = monde(jeu)
d, i = cKDTree(r["V"]).query(P, k=8); w = 1 / np.maximum(d, 1e-3) ** 2
W = (Wr[i] * w[:, :, None]).sum(1) / w.sum(1)[:, None]
# 2. tête gardée : les poids de Cethiel, au sommet près
c = np.load(cs); noms_c = [str(x) for x in c["noms"]]
Wc = np.zeros((len(c["V"]), len(os_jeu)))
for k, n in enumerate(noms_c):
    if n in os_jeu: Wc[:, os_jeu.index(n)] = c["W"][:, k]
g = bpy.data.objects["garde"]; G = monde(g); d, i = cKDTree(c["V"]).query(G)
print("tête gardée : écart max à Cethiel %.4f" % d.max())
Wg = Wc[i]
# la peau près de la tête et des pièces gardées prend leurs poids : sinon elle s'ouvre à la nuque quand le cou plie
RAYON = float(os.environ.get("RAYON", "0.4"))
d, k = cKDTree(G).query(P); b = np.clip(1 - d / RAYON, 0, 1)[:, None]
W = (1 - b) * W + b * Wg[k]
W = lisser(jeu.data, W, int(os.environ.get("LISSE_POIDS", "6")))
poser(jeu, W, os_jeu)
poser(g, Wg, os_jeu)
bpy.ops.wm.save_as_mainfile(filepath=out)
if out_glb:
    for o in sc.objects: o.select_set(o.type in ("MESH", "ARMATURE", "EMPTY"))
    bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", use_selection=True, export_animations=True,
                              export_animation_mode="ACTIONS", export_image_format="JPEG", export_jpeg_quality=90)
    print("écrit", out_glb)
