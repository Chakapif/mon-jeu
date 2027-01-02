# pic-jeu.py : le pic lointain pour le jeu ; un maillage nu (.glb, sans image) et deux images webp
import bpy, os, sys
D = os.path.expandvars("$JEU/agents/nature"); S = D + "/jeu"; os.makedirs(S, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=D + "/leger/pic-cervin.glb", merge_vertices=True)
o = [x for x in bpy.data.objects if x.type == "MESH"][0]
for i in bpy.data.images:
    if i.size[0]: print("[pic] image", i.name, list(i.size), i.colorspace_settings.name)
import numpy as np
from PIL import Image
for i in bpy.data.images:
    if not i.size[0]: continue
    n = "relief" if i.colorspace_settings.name != "sRGB" else "couleur"
    p = np.empty(i.size[0] * i.size[1] * 4, "f"); i.pixels.foreach_get(p); p = (np.clip(p.reshape(i.size[1], i.size[0], 4)[::-1, :, :3], 0, 1) * 255 + .5).astype("u1")
    m = Image.fromarray(p).resize((1024, 1024), Image.LANCZOS); m.save("%s/pic_glace_%s.webp" % (S, n), quality=86, method=6)
    print("[pic]", n, os.path.getsize("%s/pic_glace_%s.webp" % (S, n)) // 1024, "Ko")
o.data.materials.clear(); bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o; o.name = o.data.name = "Pic"
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM"); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
# le morceau de carte est carré, ses bords sont coupés net : les flancs descendent jusqu'au sol, sans cercle régulier
c = np.empty(len(o.data.vertices) * 3, "f"); o.data.vertices.foreach_get("co", c); c = c.reshape(-1, 3); an = np.arctan2(c[:, 1], c[:, 0]); r = np.hypot(c[:, 0], c[:, 1]) / 400 * (1 + .05 * np.sin(3 * an + 1) + .04 * np.sin(7 * an + 2) + .025 * np.sin(13 * an))
t = np.clip((1.0 - r) / .42, 0, 1); c[:, 2] *= t * t * (3 - 2 * t); o.data.vertices.foreach_set("co", c.ravel()); o.data.update(); k = int(c[:, 2].argmax()); print("[pic] sommet en", c[k].round())
m = o.modifiers.new("r", "DECIMATE"); m.ratio = 2400 / len(o.data.polygons); m.use_collapse_triangulate = True; bpy.ops.object.modifier_apply(modifier="r"); o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
bpy.ops.export_scene.gltf(filepath=S + "/pic_glace.glb", use_selection=True, export_format="GLB", export_animations=False, export_materials="NONE")
print("[pic] maillage", len(o.data.polygons), "triangles", os.path.getsize(S + "/pic_glace.glb") // 1024, "Ko", [tuple(round(c) for c in b) for b in (o.bound_box[0], o.bound_box[6])])
