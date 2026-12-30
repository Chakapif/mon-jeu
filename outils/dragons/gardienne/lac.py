"""La gardienne au bord de l'eau, avec le héros (rôdeur du jeu) pour l'échelle."""
import bpy, sys, math, os
from mathutils import Vector
argv = sys.argv[sys.argv.index("--")+1:]
blend, heros, pre = argv[:3]
bpy.ops.wm.open_mainfile(filepath=blend)
sc = bpy.context.scene
avant = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=heros)
neufs = [o for o in bpy.data.objects if o not in avant]
racine = bpy.data.objects.new("HEROS", None); sc.collection.objects.link(racine)
for o in neufs:
    if o.name.startswith("Icosphere"): o.hide_render = True
    if o.parent is None: o.parent = racine
from mathutils import Matrix
for arm in [o for o in neufs if o.type == 'ARMATURE']:
    for nom in ("upperarm.l", "upperarm.r"):
        pb = arm.pose.bones.get(nom)
        if pb is None: continue
        v = (pb.tail - pb.head).normalized()
        but = (Vector((0, 0, -1)) * 0.95 + Vector((v.x, v.y, 0)) * 0.25).normalized()
        q = v.rotation_difference(but)
        h = pb.head.copy()
        pb.matrix = Matrix.Translation(h) @ q.to_matrix().to_4x4() @ Matrix.Translation(-h) @ pb.matrix
        bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
zs = []
for o in neufs:
    if o.type == 'MESH' and not o.hide_render:
        ev = o.evaluated_get(dg); m = ev.to_mesh(); zs += [(ev.matrix_world @ v.co).z for v in m.vertices]; ev.to_mesh_clear()
print("heros hauteur", max(zs) - min(zs))
racine.location = (3.2, -13.5, -min(zs)); racine.rotation_euler = (0, 0, math.radians(200))
# sol de terre et d'herbe rase, puis l'eau à gauche de la bête
bpy.ops.mesh.primitive_plane_add(size=300, location=(0, 0, 0)); sol = bpy.context.object
ms = bpy.data.materials.new("sol"); ms.use_nodes = True; N = ms.node_tree.nodes; L = ms.node_tree.links
p = N["Principled BSDF"]; no = N.new('ShaderNodeTexNoise'); no.inputs["Scale"].default_value = 0.4; no.inputs["Detail"].default_value = 10
ra = N.new('ShaderNodeValToRGB'); L.new(no.outputs["Fac"], ra.inputs[0])
ra.color_ramp.elements[0].color = (0.10, 0.11, 0.05, 1); ra.color_ramp.elements[1].color = (0.22, 0.19, 0.13, 1)
L.new(ra.outputs[0], p.inputs["Base Color"]); p.inputs["Roughness"].default_value = 1
sol.data.materials.append(ms)
bpy.ops.mesh.primitive_plane_add(size=300, location=(-158, 0, 0.05)); eau = bpy.context.object
me = bpy.data.materials.new("eau"); me.use_nodes = True
pe = me.node_tree.nodes["Principled BSDF"]; pe.inputs["Base Color"].default_value = (0.02, 0.035, 0.04, 1); pe.inputs["Roughness"].default_value = 0.04
eau.data.materials.append(me)
for i in range(14):   # galets de la rive
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1, location=(-8 + math.sin(i*2.1)*0.6, -18 + i*3.0, 0))
    g = bpy.context.object; g.scale = (0.6 + (i*37 % 7)/7, 0.5 + (i*13 % 5)/6, 0.35); g.data.materials.append(ms)
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.50, 0.56, 0.64, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.7
sun = bpy.data.lights.new("soleil", "SUN"); sun.energy = 3.0; sun.angle = 0.2
so = bpy.data.objects.new("soleil", sun); sc.collection.objects.link(so); so.rotation_euler = (math.radians(55), 0, math.radians(-40))
sc.render.engine = 'CYCLES'; sc.cycles.samples = int(os.environ.get('ECH', '24')); sc.cycles.use_denoising = True; sc.cycles.device = 'CPU'
sc.render.resolution_x = 1200; sc.render.resolution_y = 700; sc.render.image_settings.file_format = 'JPEG'
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
for nom, p_, c_, lens in (("heros_dos", (7.0, -22.0, 2.6), (0.5, -6.0, 3.0), 35), ("large", (-2.0, -34.0, 5.0), (0.0, -6.0, 2.5), 40)):
    cam.location = Vector(p_); cam.data.lens = lens
    cam.rotation_euler = (Vector(c_) - Vector(p_)).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = f"{pre}_{nom}.jpg"; bpy.ops.render.render(write_still=True)
