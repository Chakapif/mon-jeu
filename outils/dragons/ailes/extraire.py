"""Range l'objet « base » d'un .blend dans un .npz : sommets, triangles, UV par coin, chemins des images.

    python3 extraire.py <base.blend> <sortie.npz>
"""
import bpy, sys, numpy as np
bpy.ops.wm.open_mainfile(filepath=sys.argv[1])
o = bpy.data.objects[sys.argv[3] if len(sys.argv) > 3 else "base"]
me = o.data; me.calc_loop_triangles()
V = np.empty(len(me.vertices) * 3, 'f4'); me.vertices.foreach_get('co', V); V = V.reshape(-1, 3)
mw = np.array(o.matrix_world); V = V @ mw[:3, :3].T + mw[:3, 3]
F = np.empty(len(me.loop_triangles) * 3, 'i4'); me.loop_triangles.foreach_get('vertices', F); F = F.reshape(-1, 3)
L = np.empty(len(me.loop_triangles) * 3, 'i4'); me.loop_triangles.foreach_get('loops', L)
uv = np.empty(len(me.loops) * 2, 'f4'); me.uv_layers[0].data.foreach_get('uv', uv); UV = uv.reshape(-1, 2)[L].reshape(-1, 3, 2)
imgs = [im.filepath_from_user() or im.name for im in bpy.data.images]
np.savez_compressed(sys.argv[2], V=V.astype('f4'), F=F, UV=UV, images=np.array(imgs))
print("extrait", len(V), len(F), imgs)
