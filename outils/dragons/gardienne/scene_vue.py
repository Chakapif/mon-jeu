import math
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
_sol = bpy.context.object; _ms = bpy.data.materials.new("sol"); _ms.use_nodes = True
_ms.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.32, 0.30, 0.27, 1)
_ms.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1
_sol.data.materials.append(_ms)
_w = bpy.data.worlds.new("w"); sc.world = _w; _w.use_nodes = True
_w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.6, 0.68, 1); _w.node_tree.nodes["Background"].inputs[1].default_value = 0.6
_sun = bpy.data.lights.new("soleil", "SUN"); _sun.energy = 3.2; _sun.angle = 0.15
_so = bpy.data.objects.new("soleil", _sun); sc.collection.objects.link(_so)
_so.rotation_euler = (math.radians(50), 0, math.radians(35))
sc.render.engine = 'CYCLES'; sc.cycles.samples = int(os.environ.get('ECH', '10')); sc.cycles.use_denoising = True; sc.cycles.device = 'CPU'
sc.render.resolution_x = int(os.environ.get('LX', '800')); sc.render.resolution_y = int(os.environ.get('LY', '480'))
sc.render.image_settings.file_format = 'JPEG'
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
def viser(p, c, lens=50):
    cam.location = Vector(p); cam.data.lens = lens
    cam.rotation_euler = (Vector(c) - Vector(p)).to_track_quat('-Z', 'Y').to_euler()
VUES_ = {"profil": ((24, -0.5, 3.5), (0, -0.5, 2.4), 50), "trois_quarts": ((16, -17, 6), (0, -1, 2.2), 50)}
