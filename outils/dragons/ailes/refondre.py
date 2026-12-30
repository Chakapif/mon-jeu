"""Refond en une seule peau close (remaillage par voxels) les objets d'un .blend : corps de la base et pièces de
Cethiel, pièces non soudées comprises. Sert de maillage haut avant décimation et cuisson.

    [VOXEL=0.04] [OBJETS=bete,tete] python3 refondre.py <assemble.blend> <sortie.blend>
"""
import bpy, sys, os, time
bpy.ops.wm.open_mainfile(filepath=sys.argv[1])
noms = os.environ.get("OBJETS", "bete,tete").split(",")
obs = [bpy.data.objects[n] for n in noms if n in bpy.data.objects]
bpy.ops.object.select_all(action="DESELECT")
cop = []
for o in obs:
    c = o.copy(); c.data = o.data.copy(); bpy.context.scene.collection.objects.link(c); cop.append(c)
for c in cop: c.select_set(True)
bpy.context.view_layer.objects.active = cop[0]
bpy.ops.object.join(); r = bpy.context.object; r.name = "refondu"
t = time.time()
r.data.remesh_voxel_size = float(os.environ.get("VOXEL", "0.04")); r.data.use_remesh_fix_poles = True
bpy.ops.object.voxel_remesh()
print("refondu", len(r.data.vertices), "sommets", len(r.data.polygons), "faces en %.0f s" % (time.time() - t))
for o in obs: o.hide_render = True
bpy.ops.wm.save_as_mainfile(filepath=sys.argv[2])
