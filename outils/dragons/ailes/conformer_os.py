"""Pose une bête munie d'os sur ceux de Cethiel : ses propres poids, renommés, disent quel os de Cethiel porte chaque sommet.

    python3 conformer_os.py <scene.gltf> <reperes.json> <os_cethiel.json> <sortie.npz>

Les ailes (et la tête, remplacée par celle de Cethiel) sont retirées par leurs poids ; les couleurs par sommet suivent.
"""
import bpy, sys, json, numpy as np
src, R, C, out = sys.argv[1], json.load(open(sys.argv[2])), json.load(open(sys.argv[3])), sys.argv[4]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ao = next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE'); ao.data.pose_position = 'REST'
if ao.animation_data: ao.animation_data.action = None
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
cibles = sorted({v for v in R["poids"].values()})
VV, FF, CC, WW, MM = [], [], [], [], []; n0 = 0
for o in [o for o in bpy.context.scene.objects if o.type == 'MESH']:
    e = o.evaluated_get(dg); me = e.to_mesh(); me.calc_loop_triangles()
    V = np.empty(len(me.vertices) * 3, 'f4'); me.vertices.foreach_get('co', V); V = V.reshape(-1, 3)
    mw = np.array(o.matrix_world); V = V @ mw[:3, :3].T + mw[:3, 3]
    F = np.empty(len(me.loop_triangles) * 3, 'i4'); me.loop_triangles.foreach_get('vertices', F); F = F.reshape(-1, 3)
    mi = np.empty(len(me.loop_triangles), 'i4'); me.loop_triangles.foreach_get('material_index', mi)
    mats = [m.name if m else "" for m in o.data.materials]
    # couleur : couleur de la matière x couleur du sommet
    base = np.array([list(m.node_tree.nodes["Principled BSDF"].inputs[0].default_value) if m and m.use_nodes else [1, 1, 1, 1] for m in o.data.materials] or [[1, 1, 1, 1]], 'f4')
    if me.color_attributes:
        ca = me.color_attributes[0]; col = np.empty(len(ca.data) * 4, 'f4'); ca.data.foreach_get('color', col); col = col.reshape(-1, 4)
        if ca.domain == 'CORNER':
            Lp = np.empty(len(me.loop_triangles) * 3, 'i4'); me.loop_triangles.foreach_get('loops', Lp); cc = col[Lp].reshape(-1, 3, 4)
        else:
            cc = col[F]
    else:
        cc = np.ones((len(F), 3, 4), 'f4')
    cc = cc * base[mi][:, None, :]
    W = np.zeros((len(V), len(cibles)), 'f4')
    vg = {g.index: g.name for g in o.vertex_groups}
    for v in o.data.vertices:
        for g in v.groups:
            nom = vg[g.group]
            cle = next((k for k in R["poids"] if nom.startswith(k)), None)
            if cle: W[v.index, cibles.index(R["poids"][cle])] += g.weight
    VV.append(V); FF.append(F + n0); CC.append(cc); WW.append(W); MM.append(np.array(mats)[mi] if mats else np.full(len(F), "")); n0 += len(V)
    e.to_mesh_clear()
V, F, COL, W, MAT = np.concatenate(VV).astype('f8'), np.concatenate(FF), np.concatenate(CC), np.concatenate(WW), np.concatenate(MM)
W /= np.maximum(W.sum(1, keepdims=True), 1e-6)
import os
ret = W[:, [cibles.index(x) for x in R["retirer"] if x in cibles]].sum(1) > float(os.environ.get("SEUIL", "0.5"))
garde = ~ret[F].any(1) & ~np.isin(MAT, ["Wing_membrane"])
print("faces", len(F), "gardées", garde.sum())
P = R["points"]
def pts(n, s):
    a, b = np.array(P[R["os"][n][0]], float), np.array(P[R["os"][n][1]], float)
    if s < 0: a[0], b[0] = -a[0], -b[0]
    return a, b
def repere(a, b):
    e1 = (b - a) / np.linalg.norm(b - a)
    lat = np.array([1.0, 0, 0]) if abs(e1[0]) < 0.8 else np.array([0, 0, 1.0])
    e2 = lat - (lat @ e1) * e1; e2 /= np.linalg.norm(e2)
    return np.stack([e1, e2, np.cross(e1, e2)])
EP = R["epaisseur"]
Vn = np.zeros_like(V); tot = np.zeros(len(V))
for j, nom in enumerate(cibles):
    if nom == "AILE": continue
    base = nom
    for s, cote in ((1, "_L"), (-1, "_R")) if nom.startswith("leg_") else ((0, ""),):
        m = W[:, j] > 1e-4
        if s: m &= (V[:, 0] * s > 0)
        if not m.any(): continue
        a, b = pts(base, s or 1)
        ca, cb = np.array(C[base + cote][0]), np.array(C[base + cote][1])
        cb = ca + (cb - ca) * R.get("portion", {}).get(base, 1.0)  # os plus long que la chair (pieds)
        L = np.linalg.norm(cb - ca) / np.linalg.norm(b - a)
        e = R["os"][base][2]
        M = repere(ca, cb).T @ np.diag([L, EP * e, EP * e]) @ repere(a, b)
        Vn[m] += W[m, j:j + 1] * (ca + (V[m] - a) @ M.T); tot[m] += W[m, j]
Vn /= np.maximum(tot[:, None], 1e-6)
# noms par côté pour la peau du jeu
noms = []
for nom in cibles:
    noms += [nom + "_L", nom + "_R"] if nom.startswith("leg_") else [nom]
W2 = np.zeros((len(V), len(noms)), 'f4')
for j, nom in enumerate(cibles):
    if nom.startswith("leg_"):
        g = V[:, 0] > 0
        W2[g, noms.index(nom + "_L")] = W[g, j]; W2[~g, noms.index(nom + "_R")] = W[~g, j]
    else:
        W2[:, noms.index(nom)] = W[:, j]
Fg = F[garde]; u, inv = np.unique(Fg, return_inverse=True)
Vn, W2, Fg = Vn[u], W2[u], inv.reshape(-1, 3)
k = np.argsort(-W2, 1)[:, :4]; w = np.take_along_axis(W2, k, 1); w /= np.maximum(w.sum(1, keepdims=True), 1e-6)
np.savez_compressed(out, V=Vn.astype('f4'), F=Fg.astype('i4'), COL=COL[garde].astype('f4'), MAT=MAT[garde], joints=k.astype('u1'), wts=w.astype('f4'), noms=np.array(noms),
                    UV=np.zeros((len(Fg), 3, 2), 'f4'), images=np.array([]))
print("posé", len(Vn), len(Fg), Vn.min(0).round(2), Vn.max(0).round(2))
