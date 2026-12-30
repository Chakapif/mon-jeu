"""Photographie une base de dragon à la même échelle et dans les mêmes vues que Cethiel, pour les comparer.

    python3 comparer.py <modele.glb|gltf> <sortie_prefixe> <rotation_z_degres> [geste]

La bête est tournée tête vers -Y, mise à 10 m de long, posée au sol ; deux vues (côté, trois quarts) sous le même soleil.
"""
import bpy, sys, math, mathutils
src, out, rz = sys.argv[1], sys.argv[2], float(sys.argv[3]); anim = sys.argv[4] if len(sys.argv) > 4 else None
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
sc = bpy.context.scene
roots = [o for o in sc.objects if o.parent is None]
piv = bpy.data.objects.new("piv", None); sc.collection.objects.link(piv)
for o in roots: o.parent = piv
piv.rotation_euler = (0, 0, math.radians(rz))
if anim:
    for o in sc.objects:
        if o.type == 'ARMATURE' and o.animation_data:
            act = bpy.data.actions.get(anim) or next((a for a in bpy.data.actions if a.name.startswith(anim)), None)
            o.animation_data.action = act
    sc.frame_set(1)
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
pts = []
for o in sc.objects:
    if o.type != 'MESH' or o.name == "sol": continue
    e = o.evaluated_get(dg); m = e.to_mesh(); vs = m.vertices; st = max(1, len(vs)//30000)
    pts += [o.matrix_world @ vs[i].co for i in range(0, len(vs), st)]; e.to_mesh_clear()
mn = mathutils.Vector([min(p[i] for p in pts) for i in range(3)]); mx = mathutils.Vector([max(p[i] for p in pts) for i in range(3)])
L = mx.y - mn.y; s = 10.0 / L
piv.scale = (s, s, s); piv.location = (-(mn.x+mx.x)/2*s, -(mn.y+mx.y)/2*s, -mn.z*s)
bpy.context.view_layer.update()
H = (mx.z - mn.z) * s
print("TAILLE", L, "H", H)
bpy.ops.mesh.primitive_plane_add(size=60); sol = bpy.context.object; sol.name = "sol"
ms = bpy.data.materials.new("sol"); ms.use_nodes = True; ms.node_tree.nodes["Principled BSDF"].inputs[0].default_value = (0.32, 0.36, 0.25, 1); sol.data.materials.append(ms)
sc.render.engine = 'CYCLES'; sc.cycles.samples = 48; sc.cycles.device = 'CPU'
sc.render.resolution_x = 900; sc.render.resolution_y = 620
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.72, 0.85, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.8
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN')); sc.collection.objects.link(sun)
sun.data.energy = 4; sun.rotation_euler = (math.radians(45), 0, math.radians(-35)); sun.data.color = (1, 0.95, 0.88)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.lens = 50
c = mathutils.Vector((0, 0, H * 0.45))
for k, (az, el) in enumerate([(0, 8), (-40, 15)]):
    d = mathutils.Vector((math.cos(math.radians(az))*math.cos(math.radians(el)), math.sin(math.radians(az))*math.cos(math.radians(el)), math.sin(math.radians(el))))
    cam.location = c + d * 17
    cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = f"{out}_{k}.png"
    bpy.ops.render.render(write_still=True)
