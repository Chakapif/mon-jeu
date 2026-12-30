"""Écrit la peau de la Cethiel du jeu au repos (repère Blender) : sommets, triangles, matière, os dominant, UV.

    python3 cethiel_repos.py <boss_resculpte.glb> <cethiel_repos.npz>
"""
import bpy, sys, numpy as np
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=sys.argv[1])
ao = next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE'); ao.data.pose_position = 'REST'
if ao.animation_data: ao.animation_data.action = None
bpy.context.view_layer.update()
o = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
dg = bpy.context.evaluated_depsgraph_get(); e = o.evaluated_get(dg); me = e.to_mesh(); me.calc_loop_triangles()
V = np.empty(len(me.vertices) * 3, 'f4'); me.vertices.foreach_get('co', V); V = V.reshape(-1, 3)
mw = np.array(o.matrix_world); V = V @ mw[:3, :3].T + mw[:3, 3]
F = np.empty(len(me.loop_triangles) * 3, 'i4'); me.loop_triangles.foreach_get('vertices', F); F = F.reshape(-1, 3)
M = np.empty(len(me.loop_triangles), 'i4'); me.loop_triangles.foreach_get('material_index', M)
Lp = np.empty(len(me.loop_triangles) * 3, 'i4'); me.loop_triangles.foreach_get('loops', Lp)
uv = np.empty(len(me.loops) * 2, 'f4'); me.uv_layers[0].data.foreach_get('uv', uv); UV = uv.reshape(-1, 2)[Lp].reshape(-1, 3, 2)
noms = [g.name for g in o.vertex_groups]
W = np.zeros((len(V), len(noms)), 'f4')
for v in o.data.vertices:
    for g in v.groups: W[v.index, g.group] = g.weight
mats = [m.name for m in o.data.materials]
np.savez_compressed(sys.argv[2], V=V, F=F, M=M, UV=UV, W=W, noms=np.array(noms), mats=np.array(mats))
print("cethiel", len(V), len(F), mats, V.min(0).round(2), V.max(0).round(2))
