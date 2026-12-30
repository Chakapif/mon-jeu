"""Trois vues à hauteur d'homme, la bête posée au sol : face, profil, trois quarts. À gauche la bête neuve, à droite la
Cethiel du jeu (collection « reference »), même lumière, même caméra.

    [OEIL=1.7] [DIST=19] python3 trois_vues.py <assemble.blend> <sortie.jpg>
"""
import bpy, sys, math, os, tempfile, mathutils
from PIL import Image
bpy.ops.wm.open_mainfile(filepath=sys.argv[1])
sc = bpy.context.scene
sc.render.engine = 'CYCLES'; sc.cycles.samples = int(os.environ.get("ECH", "24")); sc.cycles.device = 'CPU'
sc.render.resolution_x, sc.render.resolution_y = 900, 640
sc.view_settings.view_transform = 'AgX'
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
bg = w.node_tree.nodes["Background"]; bg.inputs[0].default_value = (0.55, 0.62, 0.72, 1); bg.inputs[1].default_value = 0.9
sun = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", 'SUN')); sc.collection.objects.link(sun)
sun.data.energy = 3.5; sun.rotation_euler = (math.radians(50), 0, math.radians(-35))
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0)); sol = bpy.context.object
ms = bpy.data.materials.new("sol"); ms.use_nodes = True; ms.node_tree.nodes["Principled BSDF"].inputs[0].default_value = (0.28, 0.3, 0.22, 1)
sol.data.materials.append(ms)
# pose au sol : le plus bas des pieds de chaque bête sur z = 0
neuf = [o for o in sc.objects if o.name in ("bete", "tete")]
ref = list(bpy.data.collections["reference"].all_objects)
def bas(obs):
    dg = bpy.context.evaluated_depsgraph_get(); z = 1e9
    for o in obs:
        if o.type != 'MESH' or o.hide_render: continue
        e = o.evaluated_get(dg); m = e.to_mesh(); z = min(z, min((o.matrix_world @ v.co).z for v in m.vertices)); e.to_mesh_clear()
    return z
for obs in (neuf, ref):
    z = bas(obs)
    for o in obs:
        if o.parent is None: o.location.z -= z
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.lens = 35
oeil, dist = float(os.environ.get("OEIL", "1.7")), float(os.environ.get("DIST", "19"))
vues = [("face", -90, (0, 1.5, 3.6)), ("profil", 0, (0, 3.2, 3.6)), ("trois quarts", -40, (0, 2.5, 3.6))]
L = []
for nom, az, cible in vues:
    c = mathutils.Vector(cible)
    cam.location = c + mathutils.Vector((math.cos(math.radians(az)), math.sin(math.radians(az)), 0)) * dist
    cam.location.z = oeil
    cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
    for k, (montre, cache) in enumerate(((neuf, ref), (ref, neuf))):
        for o in montre: o.hide_render = o.name.startswith("Icosphere")
        for o in cache: o.hide_render = True
        f = os.path.join(tempfile.gettempdir(), f"_vue{len(L)}.png"); sc.render.filepath = f; bpy.ops.render.render(write_still=True); L.append(f)
im = Image.new("RGB", (1800, 1920))
for i, f in enumerate(L): im.paste(Image.open(f).convert("RGB"), ((i % 2) * 900, (i // 2) * 640))
im.save(sys.argv[2], quality=88); print("écrit", sys.argv[2])
