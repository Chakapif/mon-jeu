"""Range un maillage d'un fichier .npz (sommets, triangles) dans un .blend, pour le regarder.

    python3 npz_blend.py <x.npz> <sortie.blend> [cle_sommets cle_triangles nom]
"""
import bpy, sys, numpy as np
d = np.load(sys.argv[1]); kv, kf, nom = (sys.argv[3:6] if len(sys.argv) > 5 else ("Vs", "Fs", "ferme"))
bpy.ops.wm.read_factory_settings(use_empty=True)
V, F = d[kv], d[kf]
me = bpy.data.meshes.new(nom); me.vertices.add(len(V)); me.vertices.foreach_set("co", V.ravel())
me.loops.add(F.size); me.loops.foreach_set("vertex_index", F.ravel())
me.polygons.add(len(F)); me.polygons.foreach_set("loop_start", np.arange(0, F.size, 3)); me.polygons.foreach_set("loop_total", np.full(len(F), 3))
me.update(); me.validate()
o = bpy.data.objects.new(nom, me); bpy.context.scene.collection.objects.link(o)
bpy.ops.wm.save_as_mainfile(filepath=sys.argv[2])
