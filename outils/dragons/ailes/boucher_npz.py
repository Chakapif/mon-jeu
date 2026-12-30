"""Bouche, en bombé, les trous d'une bête rangée en .npz (V, F, COL ou UV, poids) : les sommets neufs prennent les poids et
couleurs du plus proche sommet ancien.

    [LMIN=0.3] [ZONE="lambda c: ..."] [BOMBE=0.35] python3 boucher_npz.py <entree.npz> <sortie.npz>
"""
import bpy, bmesh, sys, os, numpy as np
from mathutils import Vector
from scipy.spatial import cKDTree
d = dict(np.load(sys.argv[1])); V, F = d["V"], d["F"]
bm = bmesh.new()
vs = [bm.verts.new(tuple(map(float, p))) for p in V]
bm.verts.ensure_lookup_table()
for f in F:
    try: bm.faces.new([vs[i] for i in f])
    except ValueError: pass
bm.faces.ensure_lookup_table(); bm.edges.ensure_lookup_table()
ancien = len(bm.verts)
bord = [e for e in bm.edges if e.is_boundary]
reste = set(bord); boucles = []
while reste:
    e = reste.pop(); b = [e]; pile = [e]
    while pile:
        x = pile.pop()
        for v in x.verts:
            for y in v.link_edges:
                if y in reste: reste.discard(y); b.append(y); pile.append(y)
    boucles.append(b)
zone = eval(os.environ.get("ZONE", "lambda c: True"))
neuves = []
for b in boucles:
    vv = {v for e in b for v in e.verts}
    c = sum((v.co for v in vv), Vector()) / len(vv); L = sum(e.calc_length() for e in b)
    print("boucle", len(b), "longueur %.2f" % L, tuple(round(x, 2) for x in c))
    if L < float(os.environ.get("LMIN", "0.3")) or not zone(c): continue
    bordp = np.array([tuple(v.co) for v in vv])
    nf = bmesh.ops.holes_fill(bm, edges=b, sides=0)["faces"]
    nf = bmesh.ops.triangulate(bm, faces=nf)["faces"]
    for _ in range(3):
        s = bmesh.ops.subdivide_edges(bm, edges=list({e for f in nf for e in f.edges}), cuts=1, use_grid_fill=True)
        nf = [f for f in set([g for g in s["geom"] if isinstance(g, bmesh.types.BMFace)] + nf) if f.is_valid]
    neuves.append((nf, bordp))
for nf, bordp in neuves:
    nf = [f for f in nf if f.is_valid]
    nv = [v for v in {v for f in nf for v in f.verts} if np.min(np.linalg.norm(bordp - np.array(tuple(v.co)), axis=1)) > 1e-6]
    for _ in range(80):
        nouv = {v: sum((e.other_vert(v).co for e in v.link_edges), Vector()) / len(v.link_edges) for v in nv if v.link_edges}
        for v, p in nouv.items(): v.co = v.co * 0.3 + p * 0.7
    bm.normal_update()
    n = sum((f.normal for f in nf), Vector()); n.normalize()
    # bombé vers le dehors : à l'opposé du centre local de la bête
    cb = Vector(bordp.mean(0)); proche = V[np.linalg.norm(V - np.array(cb), axis=1) < 1.5]
    if len(proche) and n.dot(cb - Vector(proche.mean(0))) < 0: n = -n
    for v in nv:
        dd = np.min(np.linalg.norm(bordp - np.array(tuple(v.co)), axis=1))
        v.co += n * dd * float(os.environ.get("BOMBE", "0.35"))
print("bouchées", len(neuves))
bm.verts.index_update(); bm.faces.ensure_lookup_table()
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
bm.verts.ensure_lookup_table(); bm.faces.ensure_lookup_table()
V2 = np.array([tuple(v.co) for v in bm.verts], 'f4'); F2 = np.array([[v.index for v in f.verts] for f in bm.faces], 'i4')
_, near = cKDTree(V).query(V2); near[:len(V)] = np.arange(len(V)) if len(V2) >= len(V) else near[:len(V)]
d2 = dict(d); d2["V"], d2["F"] = V2, F2
for k in ("joints", "wts", "echelle"):
    if k in d: d2[k] = d[k][near]
# données par coin : par le plus proche coin ancien
cF = V[F].mean(1); _, fn = cKDTree(cF).query(V2[F2].mean(1))
for k in ("COL", "UV", "MAT"):
    if k in d: d2[k] = d[k][fn]
np.savez_compressed(sys.argv[2], **d2); print("faces", len(F), "->", len(F2))
