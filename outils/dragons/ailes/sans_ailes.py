"""Retire les ailes d'un dragon : réunit ses morceaux et efface les faces que désigne la règle AILE.

    AILE="<expression sur X, Y, Z (centres des faces)>" python3 sans_ailes.py <scene.gltf> <sortie.blend>

La règle est écrite à la main d'après les vues quadrillées (ortho.py). L'objet gardé s'appelle « base ».
"""
import bpy, sys, os, bmesh, numpy as np
src, out = sys.argv[1], sys.argv[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ms = [o for o in bpy.context.scene.objects if o.type == 'MESH']
for o in bpy.context.scene.objects: o.select_set(o in ms)
bpy.context.view_layer.objects.active = ms[0]
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.context.view_layer.objects.active = ms[0]
bpy.ops.object.join()
o = bpy.context.object
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = o.data
n = len(me.polygons)
c = np.empty(n * 3, 'f4'); me.polygons.foreach_get('center', c); c = c.reshape(-1, 3)
X, Y, Z = c.T
aile = eval(os.environ["AILE"], {"np": np, "X": X, "Y": Y, "Z": Z})
print("faces", n, "aile", aile.sum())
bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[bm.faces[i] for i in np.flatnonzero(aile)], context='FACES')
bm.to_mesh(me); bm.free()
# tête vers -Y, X = gauche de la bête
o.name = "base"
bpy.ops.wm.save_as_mainfile(filepath=out)
