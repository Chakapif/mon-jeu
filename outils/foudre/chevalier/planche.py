"""planche.py corps.glb sortie.jpg nom@t … : chaque geste à un instant donné, de trois quarts et de côté."""
import bpy, math, os, sys
from mathutils import Vector
from PIL import Image, ImageDraw
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=sys.argv[1]); S = bpy.context.scene; S.render.fps = 30
a = next(o for o in bpy.data.objects if o.type == 'ARMATURE'); ACT = {x.name.split('_Squelette')[0]: x for x in bpy.data.actions}; print('GESTES', list(ACT))
for t in list(a.animation_data.nla_tracks): a.animation_data.nla_tracks.remove(t)
w = bpy.data.worlds.new('w'); S.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.32, .36, .42, 1)
l = bpy.data.objects.new('l', bpy.data.lights.new('l', 'SUN')); l.data.energy = 3.5; l.rotation_euler = (.9, .1, -.6); S.collection.objects.link(l); bpy.ops.mesh.primitive_plane_add(size=30)
S.render.engine = 'CYCLES'; S.cycles.device = 'CPU'; S.cycles.samples = 10; S.cycles.use_denoising = True; S.render.resolution_x = S.render.resolution_y = 330; V = []
for d in ((-.5, -1, .12), (1, -.12, .08)):
    c = bpy.data.objects.new('c', bpy.data.cameras.new('c')); c.data.type = 'ORTHO'; c.data.ortho_scale = 7.2; S.collection.objects.link(c); d = Vector(d).normalized(); c.location = Vector((0, 0, 2.6)) + d * 14; c.rotation_euler = d.to_track_quat('Z', 'Y').to_euler(); V.append(c)
L = sys.argv[3:]; n = 6; P = Image.new('RGB', (n * 330, -(-len(L) // n) * 680), (20, 20, 20))
for i, x in enumerate(L):
    nom, t = x.split('@'); a.animation_data.action = ACT[nom]
    if hasattr(a.animation_data, 'action_slot') and ACT[nom].slots: a.animation_data.action_slot = ACT[nom].slots[0]
    f = float(t) * 30; S.frame_set(int(f), subframe=f % 1)
    for k, c in enumerate(V):
        S.camera = c; S.render.filepath = '/tmp/v.png'; bpy.ops.render.render(write_still=True); P.paste(Image.open('/tmp/v.png').convert('RGB'), (i % n * 330, i // n * 680 + k * 330))
    ImageDraw.Draw(P).text((i % n * 330 + 6, i // n * 680 + 662), x, fill=(255, 230, 120))
P.save(sys.argv[2], quality=86); print('PLANCHE', P.size)
