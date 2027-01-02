"""Une roche de leger/ devient un seul fichier pour le jeu : le dessin et, dedans, sa forme simple que Godot change en collision.
  python3 roche-jeu.py <modèle>=<nom dans le jeu>[:côté des images]…   ; images en webp à part"""
import bpy, os, sys, numpy as np
from PIL import Image
D = os.path.expandvars("$JEU/agents/nature"); S = D + "/jeu/roches"; os.makedirs(S, exist_ok=True)
def prendre(f):
    avant = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f, merge_vertices=True); n = [x for x in bpy.data.objects if x not in avant]; o = [x for x in n if x.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT"); [x.select_set(True) for x in o]; bpy.context.view_layer.objects.active = o[0]
    if len(o) > 1: bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active; bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM"); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    [bpy.data.objects.remove(x) for x in n if x.name in bpy.data.objects and x is not o and x.type != "MESH"]; o.data.materials.clear(); return o
for a in sys.argv[1:]:
    M, _, r = a.partition("="); NOM, _, T = r.partition(":"); T = int(T or 1024)
    bpy.ops.wm.read_factory_settings(use_empty=True); o = prendre("%s/leger/%s.glb" % (D, M)); o.name = o.data.name = "Roche"
    for i in bpy.data.images:
        if not i.size[0]: continue
        g = "couleur" if i.colorspace_settings.name == "sRGB" else "relief"; p = np.empty(i.size[0] * i.size[1] * 4, "f"); i.pixels.foreach_get(p)
        f = "%s/%s_%s.webp" % (S, NOM, g); Image.fromarray((np.clip(p.reshape(i.size[1], i.size[0], 4)[::-1, :, :3], 0, 1) * 255 + .5).astype("u1")).resize((T, T), Image.LANCZOS).save(f, quality=84, method=6); print("[roche]", NOM, g, list(i.size), os.path.getsize(f) // 1024, "Ko")
    c = "%s/leger/%s-collision.glb" % (D, M)
    if os.path.exists(c): k = prendre(c)
    else:
        k = o.copy(); k.data = o.data.copy(); bpy.context.collection.objects.link(k); bpy.context.view_layer.objects.active = k; m = k.modifiers.new("d", "DECIMATE"); m.ratio = 350 / len(k.data.polygons); m.use_collapse_triangulate = True; bpy.ops.object.select_all(action="DESELECT"); k.select_set(True); bpy.ops.object.modifier_apply(modifier="d")
        while k.data.uv_layers: k.data.uv_layers.remove(k.data.uv_layers[0])
    k.name = k.data.name = "Forme-colonly"
    o.select_set(True); k.select_set(True); f = "%s/%s.glb" % (S, NOM); bpy.ops.export_scene.gltf(filepath=f, use_selection=True, export_format="GLB", export_animations=False, export_materials="NONE")
    print("[roche]", NOM, len(o.data.polygons), "+", len(k.data.polygons), "triangles", os.path.getsize(f) // 1024, "Ko", [[round(v, 1) for v in o.bound_box[q]] for q in (0, 6)])
for n, j in (("lave-1", "lave"),):
    for g, q in (("couleur", 1024), ("relief", 1024), ("hauteur", 512)): f = "%s/%s_%s.webp" % (S, j, g); Image.open("%s/matieres/%s/%s_%s.jpg" % (D, n, n, g)).convert("RGB" if g != "hauteur" else "L").resize((q, q), Image.LANCZOS).save(f, quality=84, method=6); print("[roche]", j, g, os.path.getsize(f) // 1024, "Ko")
