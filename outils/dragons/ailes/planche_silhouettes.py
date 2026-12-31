"""Planche de silhouettes : plusieurs bêtes en gris, même longueur (museau-bout de queue), posées au sol, de profil et
de trois quarts, mêmes caméra et lumière. Chaque bête : un .blend (tous ses maillages), une règle AILE optionnelle
(expression numpy sur X, Y, Z dans le repère du fichier ; les faces touchées sont retirées) et un nom.

    python3 planche_silhouettes.py <sortie.jpg> <x.blend|x.glb> "<AILE ou ->" "<nom>" [...]
"""
import bpy, sys, math, os, tempfile, numpy as np, mathutils
from PIL import Image, ImageDraw
out = sys.argv[1]; args = sys.argv[2:]; betes = [args[i:i + 3] for i in range(0, len(args), 3)]
def charger(f, regle):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if f.endswith(".blend"):
        bpy.ops.wm.open_mainfile(filepath=f)
    else:
        bpy.ops.import_scene.gltf(filepath=f)
        for o in bpy.context.scene.objects:
            if o.type == "ARMATURE": o.data.pose_position = "REST"
    bpy.context.view_layer.update(); dg = bpy.context.evaluated_depsgraph_get()
    VV, FF, n0 = [], [], 0
    for o in [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.hide_render and not o.name.startswith("Icosphere")]:
        e = o.evaluated_get(dg); me = e.to_mesh(); me.calc_loop_triangles()
        V = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", V); V = V.reshape(-1, 3)
        mw = np.array(o.matrix_world); V = V @ mw[:3, :3].T + mw[:3, 3]
        F = np.empty(len(me.loop_triangles) * 3, int); me.loop_triangles.foreach_get("vertices", F); F = F.reshape(-1, 3)
        VV.append(V); FF.append(F + n0); n0 += len(V); e.to_mesh_clear()
    V, F = np.concatenate(VV), np.concatenate(FF)
    if regle != "-":
        X, Y, Z = V[:, 0], V[:, 1], V[:, 2]; F = F[~eval(regle)[F].any(1)]
    return V, F
def scene(V, F):
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
    me = bpy.data.meshes.new("b"); me.from_pydata(V.tolist(), [], F.tolist()); me.update()
    for p in me.polygons: p.use_smooth = True
    o = bpy.data.objects.new("b", me); sc.collection.objects.link(o)
    m = bpy.data.materials.new("g"); m.use_nodes = True; m.node_tree.nodes["Principled BSDF"].inputs[0].default_value = (0.5, 0.5, 0.52, 1); me.materials.append(m)
    bpy.ops.mesh.primitive_plane_add(size=300); 
    sc.render.engine = "CYCLES"; sc.cycles.samples = 16; sc.cycles.device = "CPU"; sc.render.resolution_x, sc.render.resolution_y = 800, 520
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (0.7, 0.74, 0.8, 1)
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); sc.collection.objects.link(sun); sun.data.energy = 3.5; sun.rotation_euler = (math.radians(50), 0, math.radians(-35))
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.lens = 35
    return sc, cam
cases = []
LONG = None
for f, regle, nom in betes:
    V, F = charger(f, regle)
    u = np.unique(F); lo, hi = V[u].min(0), V[u].max(0)
    s = 1.0 if LONG is None else LONG / (hi[1] - lo[1])
    if LONG is None: LONG = hi[1] - lo[1]
    c = (lo + hi) / 2; V = (V - [c[0], c[1], lo[2]]) * s
    sc, cam = scene(V, F)
    for k, (az, cible) in enumerate(((0, (0, 0, 3.2)), (-40, (0, 0, 3.2)))):
        t = mathutils.Vector(cible); cam.location = t + mathutils.Vector((math.cos(math.radians(az)), math.sin(math.radians(az)), 0)) * 20; cam.location.z = 1.7
        cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
        p = os.path.join(tempfile.gettempdir(), f"_sil_{len(cases)}.png"); sc.render.filepath = p; bpy.ops.render.render(write_still=True)
        cases.append((nom, k, p))
n = len(betes); im = Image.new("RGB", (800 * n, 1040), "white"); dr = ImageDraw.Draw(im)
from PIL import ImageFont
try: police = ImageFont.truetype("DejaVuSans.ttf", 26)
except OSError:
    import glob; fs = glob.glob("/usr/share/fonts/**/DejaVuSans.ttf", recursive=True) + glob.glob("/usr/share/fonts/**/LiberationSans-Regular.ttf", recursive=True)
    police = ImageFont.truetype(fs[0], 26) if fs else None
for i, (nom, k, p) in enumerate(cases):
    j = i // 2; im.paste(Image.open(p).convert("RGB"), (800 * j, 520 * k))
    if k == 0: dr.text((800 * j + 14, 10), nom, fill=(0, 0, 0), font=police)
for k, t in enumerate(("profil", "trois quarts")): dr.text((14, 520 * k + 484), t, fill=(0, 0, 0), font=police)
im.save(out, quality=88); print("écrit", out)
