"""Construit la scène Blender du prédateur depuis peau.npz (pose choisie), matières du glb. Sauve <sortie>.blend"""
import bpy, sys, numpy as np, mathutils
argv = sys.argv[sys.argv.index("--")+1:]
glb, npz, pose, sortie = argv[:4]
L = float(argv[4]) if len(argv) > 4 else 15.0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
d = np.load(npz)
sc = bpy.context.scene
objs = []
k = 0
while f"{pose}_{k}_pos" in d:
    p = d[f"{pose}_{k}_pos"]; idx = d[f"{pose}_{k}_idx"]; uv = d[f"{pose}_{k}_uv"]
    p = np.c_[p[:, 0], -p[:, 2], p[:, 1]]
    me = bpy.data.meshes.new(f"m{k}")
    me.from_pydata(p.tolist(), [], idx.tolist())
    me.validate()
    ul = me.uv_layers.new(name="UVMap")
    li = np.zeros(len(me.loops), int); me.loops.foreach_get("vertex_index", li)
    u = uv[li].astype(float); u[:, 1] = 1 - u[:, 1]
    ul.data.foreach_set("uv", u.ravel())
    me.materials.append(bpy.data.materials[str(d[f"mat_{k}"])])
    for poly in me.polygons: poly.use_smooth = True
    o = bpy.data.objects.new(["membres", "corps", "tete", "oeil_g", "oeil_d"][k] if k < 5 else f"m{k}", me)
    sc.collection.objects.link(o); objs.append(o); k += 1
pts = np.concatenate([np.array([v.co for v in o.data.vertices]) for o in objs])
lo, hi = pts.min(0), pts.max(0)
s = L / (hi[1] - lo[1])
M = mathutils.Matrix.Scale(s, 4) @ mathutils.Matrix.Translation((-(lo[0]+hi[0])/2, -(lo[1]+hi[1])/2, -lo[2]))
for o in objs: o.data.transform(M)
for m in bpy.data.materials:
    if not m.node_tree: continue
    p = m.node_tree.nodes.get("Principled BSDF")
    if p:
        for l in list(p.inputs["Metallic"].links): m.node_tree.links.remove(l)
        p.inputs["Metallic"].default_value = 0.0
pts = np.concatenate([np.array([v.co for v in o.data.vertices]) for o in objs])
print("DIM", pts.min(0).round(2), pts.max(0).round(2))
for o in objs:
    q = np.array([v.co for v in o.data.vertices]); print("OBJ", o.name, q.mean(0).round(2), q.min(0).round(2), q.max(0).round(2))
bpy.ops.wm.save_as_mainfile(filepath=sortie)
