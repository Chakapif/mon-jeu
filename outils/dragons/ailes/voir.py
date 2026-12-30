"""Quatre vues en perspective d'un objet d'un fichier .blend, en gris (ou avec ses couleurs, GRIS=0).

    [CENTRE=x,y,z] [ZOOM=1] python3 voir.py <x.blend> <sortie.jpg> [objet]
"""
import bpy, sys, math, mathutils, os
bpy.ops.wm.open_mainfile(filepath=sys.argv[1])
sc = bpy.context.scene; nom = sys.argv[3] if len(sys.argv) > 3 else None
for o in list(sc.objects):
    if o.type == 'MESH' and nom and o.name != nom: o.hide_render = True
obj = [o for o in sc.objects if o.type == 'MESH' and not o.hide_render][0]
mat = bpy.data.materials.new("gris"); mat.use_nodes = True
mat.node_tree.nodes["Principled BSDF"].inputs[0].default_value = (0.5, 0.5, 0.52, 1)
mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.6
if os.environ.get("GRIS", "1") == "1":
    obj.data.materials.clear(); obj.data.materials.append(mat)
bb = [obj.matrix_world @ mathutils.Vector(c) for c in obj.bound_box]
c = sum(bb, mathutils.Vector()) / 8; R = max((b - c).length for b in bb)
sc.render.engine = 'CYCLES'; sc.cycles.samples = 16; sc.cycles.device = 'CPU'
sc.render.resolution_x = 800; sc.render.resolution_y = 600
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[1].default_value = 1.2
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN')); sc.collection.objects.link(sun); sun.data.energy = 4
sun.rotation_euler = (math.radians(35), 0, math.radians(120))
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
zoom = float(os.environ.get("ZOOM", "1")); cc = mathutils.Vector([float(x) for x in os.environ["CENTRE"].split(",")]) if "CENTRE" in os.environ else c
vues = [(30, 25), (150, 25), (90, 60), (-60, 10)]
from PIL import Image
L = []
for k, (az, el) in enumerate(vues):
    d = mathutils.Vector((math.cos(math.radians(az)) * math.cos(math.radians(el)), math.sin(math.radians(az)) * math.cos(math.radians(el)), math.sin(math.radians(el))))
    cam.location = cc + d * R * 2.6 / zoom
    cam.rotation_euler = (cc - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = f"/tmp/_vue_ailes_{k}.png"; bpy.ops.render.render(write_still=True); L.append(sc.render.filepath)
im = Image.new("RGB", (1600, 1200))
for k, f in enumerate(L): im.paste(Image.open(f).convert("RGB"), ((k % 2) * 800, (k // 2) * 600))
im.save(sys.argv[2], quality=85)
