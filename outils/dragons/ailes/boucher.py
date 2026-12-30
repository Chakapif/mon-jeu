"""Soude les sommets doublés, jette les miettes et bouche, en les bombant, les trous laissés par les ailes.

    ZONE="lambda c: ..." [LMIN=0.03] [BOMBE=0.45] python3 boucher.py <entree.blend> <sortie.blend>

Seules les boucles de bord assez longues et dans ZONE sont bouchées ; le bouchon est relâché, son bord ne bouge pas.
"""
import bpy, bmesh, sys, os, numpy as np
from mathutils import Vector
bpy.ops.wm.open_mainfile(filepath=sys.argv[1])
o = bpy.data.objects["base"]; me = o.data
bm = bmesh.new(); bm.from_mesh(me)
n0 = len(bm.verts)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-5)
print("soudés", n0 - len(bm.verts))
# petits morceaux isolés
bm.faces.ensure_lookup_table()
vus = set(); morceaux = []
for f in bm.faces:
    if f.index in vus: continue
    pile = [f]; m = []; vus.add(f.index)
    while pile:
        g = pile.pop(); m.append(g)
        for e in g.edges:
            for k in e.link_faces:
                if k.index not in vus: vus.add(k.index); pile.append(k)
    morceaux.append(m)
morceaux.sort(key=len, reverse=True)
SEUIL = int(os.environ.get("MORCEAU", "400"))
jetes = [f for m in morceaux if len(m) < SEUIL for f in m]
print("morceaux", len(morceaux), "jetés", len([m for m in morceaux if len(m) < SEUIL]), "faces", len(jetes))
bmesh.ops.delete(bm, geom=jetes, context='FACES')
# boucles de bord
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
faits = 0; neuves = []
for b in boucles:
    vs = {v for e in b for v in e.verts}
    c = sum((v.co for v in vs), Vector()) / len(vs)
    L = sum(e.calc_length() for e in b)
    if L < float(os.environ.get("LMIN", "0.03")) or not zone(c): continue
    bordp0 = np.array([tuple(v.co) for v in vs])
    r = bmesh.ops.holes_fill(bm, edges=b, sides=0)
    nf = r["faces"]
    if not nf: continue
    t = bmesh.ops.triangulate(bm, faces=nf)
    nf = t["faces"]
    for _ in range(3):
        s = bmesh.ops.subdivide_edges(bm, edges=list({e for f in nf for e in f.edges if not e.is_boundary and all(len(e.link_faces) == 2 for _ in [0])}), cuts=1, use_grid_fill=True)
        nf = [f for f in s["geom"] if isinstance(f, bmesh.types.BMFace)] + nf
        nf = [f for f in set(nf) if f.is_valid]
    neuves.append((nf, bordp0, c, L)); faits += 1
print("boucles", len(boucles), "bouchées", faits)
# relâcher les sommets neufs (le bord ne bouge pas), puis bomber vers l'extérieur
for nf, bordp, c, L in neuves:
    nf = [f for f in nf if f.is_valid]
    tous = {v for f in nf for v in f.verts}
    nv = [v for v in tous if np.min(np.linalg.norm(bordp - np.array(tuple(v.co)), axis=1)) > 1e-6]
    for _ in range(60):
        nouv = {}
        for v in nv:
            nb = [e.other_vert(v).co for e in v.link_edges]
            if nb: nouv[v] = sum(nb, Vector()) / len(nb)
        for v, p in nouv.items(): v.co = v.co * 0.3 + p * 0.7
    bm.normal_update()
    n = sum((f.normal for f in nf), Vector()); n.normalize()
    for v in nv:
        d = np.min(np.linalg.norm(bordp - np.array(tuple(v.co)), axis=1))
        v.co += n * (d * float(os.environ.get("BOMBE", "0.45")))
    print("bouchon", len(nv), "sommets, bord", len(bordp), "centre", tuple(round(x, 3) for x in c))
bm.to_mesh(me); bm.free()
bpy.ops.wm.save_as_mainfile(filepath=sys.argv[2])
