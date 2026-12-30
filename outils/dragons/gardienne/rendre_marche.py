"""Rend la marche de la gardienne, de profil et de trois-quarts : gardienne.blend + walk.npz -> images."""
import bpy, sys, numpy as np, mathutils, os
from mathutils import Vector
argv = sys.argv[sys.argv.index("--")+1:]
blend, peau, marche, pre = argv[:4]
bpy.ops.wm.open_mainfile(filepath=blend)
sc = bpy.context.scene
d, w = np.load(peau), np.load(marche)
def axes(p): return np.c_[p[:, 0], -p[:, 2], p[:, 1]]
ref = np.concatenate([axes(d[f"idle_{k}_pos"]) for k in range(5)])
lo, hi = ref.min(0), ref.max(0); s = 15.0 / (hi[1] - lo[1]); dec = np.array([(lo[0]+hi[0])/2, (lo[1]+hi[1])/2, lo[2]])
def norm(p): return (axes(p) - dec) * s
corps = ["membres", "corps", "tete", "oeil_g", "oeil_d"]
O = {o.name: o for o in bpy.data.objects}
# les yeux ont été recentrés : on garde leur décalage
base_pos = {}
for k, nom in enumerate(corps):
    o = O[nom]; base_pos[nom] = norm(d[f"idle_{k}_pos"])
# ancres des ajouts : trois sommets du corps les plus proches
tous = np.concatenate([base_pos[n] for n in corps[:3]])
kd = mathutils.kdtree.KDTree(len(tous))
for i, p in enumerate(tous): kd.insert(p, i)
kd.balance()
ajouts = [o for o in bpy.data.objects if o.type == 'MESH' and o.name not in corps and o.name != "Plane"]
ancres = {}
for o in ajouts:
    mw = o.matrix_world
    ancres[o.name] = [[i for _, i, _ in kd.find_n(mw @ v.co, 3)] for v in o.data.vertices]
    o.data.transform(mw); o.matrix_world = mathutils.Matrix.Identity(4)
    ancres[o.name + "_0"] = np.array([v.co[:] for v in o.data.vertices])
n = sum(1 for k in w.files if k.endswith("_0") and k.startswith("f"))
seule = os.environ.get("VUES", "profil")
import importlib.util
# scène de prise de vue : reprise de vues.py (sol, ciel, soleil, caméra)
exec(open(str(__import__("pathlib").Path(__file__).with_name("scene_vue.py"))).read())
for f in range(n):
    pos = {nom: norm(w[f"f{f}_{k}"]) for k, nom in enumerate(corps)}
    for nom in corps[:3]:
        O[nom].data.vertices.foreach_set("co", pos[nom].astype(np.float32).ravel()); O[nom].data.update()
    for nom in corps[3:]:
        c = pos[nom].mean(0); O[nom].location = Vector(c) + Vector((0, 0.03, -0.02))
    tp = np.concatenate([pos[x] for x in corps[:3]]); dep = tp - tous
    for o in ajouts:
        idx = np.array(ancres[o.name]); nv = ancres[o.name + "_0"] + dep[idx].mean(1)
        o.data.vertices.foreach_set("co", nv.astype(np.float32).ravel()); o.data.update()
    for nom in seule.split(","):
        viser(*VUES_[nom]); sc.render.filepath = f"{pre}_{nom}_{f:02d}.jpg"
        bpy.ops.render.render(write_still=True)
