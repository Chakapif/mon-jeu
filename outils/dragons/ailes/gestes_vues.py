"""Planche des gestes : la bête greffée, de trois quarts, au milieu de chacun des gestes demandés, pour voir si la peau
suit les os sans se déchirer.

    [GESTES=marche,attaque,charge,crache,recul_tete,mort] [T=0.5] [GRIS=1] python3 gestes_vues.py <greffe.blend> <sortie.jpg>
"""
import bpy, sys, os, math, tempfile, mathutils
from PIL import Image
bpy.ops.wm.open_mainfile(filepath=sys.argv[1])
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.samples = int(os.environ.get("ECH", "8")); sc.cycles.device = "CPU"
sc.render.resolution_x, sc.render.resolution_y = 640, 460; sc.view_settings.view_transform = "AgX"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.62, 0.72, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.5
sun = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", "SUN")); sc.collection.objects.link(sun)
sun.data.energy = 1.8; sun.rotation_euler = (math.radians(50), 0, math.radians(-35))
if os.environ.get("GRIS", "1") == "1":
    for m in bpy.data.materials:
        if not m.node_tree: continue
        for pb in [n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"]:
            for nom, val in (("Base Color", (0.42, 0.42, 0.44, 1)), ("Roughness", 0.65), ("Metallic", 0.0)):
                for l in list(pb.inputs[nom].links): m.node_tree.links.remove(l)
                pb.inputs[nom].default_value = val
for o in sc.objects:
    if o.name.startswith("Icosphere"): o.hide_render = True
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
arm = next(o for o in sc.objects if o.type == "ARMATURE"); arm.animation_data_create()
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.lens = 35; c = mathutils.Vector((0, 2.5, 3.6)); az = math.radians(-40)
cam.location = c + mathutils.Vector((math.cos(az), math.sin(az), 0)) * 21; cam.location.z = 2.5
cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
L = []
for nom in os.environ.get("GESTES", "marche,attaque,charge,crache,recul_tete,mort").split(","):
    a = bpy.data.actions[nom]; arm.animation_data.action = a
    if hasattr(arm.animation_data, "action_slot") and a.slots: arm.animation_data.action_slot = a.slots[0]
    f0, f1 = a.frame_range; sc.frame_set(int(f0 + float(os.environ.get("T", "0.5")) * (f1 - f0)))
    f = os.path.join(tempfile.gettempdir(), "_geste%d.png" % len(L)); sc.render.filepath = f
    bpy.ops.render.render(write_still=True); L.append(f)
im = Image.new("RGB", (640 * 3, 460 * ((len(L) + 2) // 3)))
for i, f in enumerate(L): im.paste(Image.open(f).convert("RGB"), ((i % 3) * 640, (i // 3) * 460))
im.save(sys.argv[2], quality=88); print("écrit", sys.argv[2])
