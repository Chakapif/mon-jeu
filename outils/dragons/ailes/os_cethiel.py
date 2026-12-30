"""Écrit la place des os de Cethiel au repos (début, fin, parent), d'après boss.glb.

    python3 os_cethiel.py <boss.glb> <sortie.json>
"""
import bpy, sys, json
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=sys.argv[1])
ao = next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE')
d = {}
for b in ao.data.bones:
    h = ao.matrix_world @ b.head_local; t = ao.matrix_world @ b.tail_local
    d[b.name] = [list(map(lambda x: round(x, 3), h)), list(map(lambda x: round(x, 3), t)), b.parent.name if b.parent else None]
json.dump(d, open(sys.argv[2], "w"), indent=0)
for k, v in d.items(): print(k, v)
