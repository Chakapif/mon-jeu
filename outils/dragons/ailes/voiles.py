"""Retire les restes de membrane : les nappes minces (une face qui en voit une autre, de dos, à moins de EPAIS).

    ZONE="lambda c: ..." [EPAIS=0.005] [AIRE=0.0004] python3 voiles.py <entree.blend> <sortie.blend>
"""
import bpy, bmesh, sys, os, numpy as np
from mathutils.bvhtree import BVHTree
bpy.ops.wm.open_mainfile(filepath=sys.argv[1])
o = bpy.data.objects["base"]; me = o.data
bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table(); bm.normal_update()
arbre = BVHTree.FromBMesh(bm)
zone = eval(os.environ.get("ZONE", "lambda c: True"))
EP = float(os.environ.get("EPAIS", "0.005"))
minces = set()
for f in bm.faces:
    c = f.calc_center_median()
    if not zone(c): continue
    n = f.normal
    h = arbre.ray_cast(c - n * 1e-5, -n, EP)
    if h[0] is not None and h[2] != f.index and bm.faces[h[2]].normal.dot(n) < -0.3:
        minces.add(f.index)
print("faces minces", len(minces))
# nappes : morceaux connexes de faces minces, assez grands
vus = set(); nappes = []
for i in minces:
    if i in vus: continue
    pile = [i]; m = []; vus.add(i)
    while pile:
        g = pile.pop(); m.append(g)
        for e in bm.faces[g].edges:
            for k in e.link_faces:
                if k.index in minces and k.index not in vus: vus.add(k.index); pile.append(k.index)
    nappes.append(m)
AMIN = float(os.environ.get("AIRE", "0.0004"))
jetees = [i for m in nappes if sum(bm.faces[j].calc_area() for j in m) > AMIN for i in m]
print("nappes", len(nappes), "retirées", sum(1 for m in nappes if sum(bm.faces[j].calc_area() for j in m) > AMIN), "faces", len(jetees))
bmesh.ops.delete(bm, geom=[bm.faces[i] for i in jetees], context='FACES')
# miettes laissées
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
bmesh.ops.delete(bm, geom=[f for m in morceaux[1:] if len(m) < 3000 for f in m], context='FACES')
print("morceaux", [len(m) for m in morceaux[:5]])
bm.to_mesh(me); bm.free()
bpy.ops.wm.save_as_mainfile(filepath=sys.argv[2])
