"""Un modèle de leger/ devient ce que le jeu attend : un maillage nu (.glb) et ses images en webp.
  python3 pour-le-jeu.py <modèle> <nom dans le jeu> <nom du nœud> <côté des images>   ; « -col » à la fin du nœud : Godot en fait aussi la collision"""
import bpy, os, sys, numpy as np
from PIL import Image
M, NOM, NOEUD, T = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]); D = os.path.expandvars("$JEU/agents/nature"); S = D + "/jeu"; os.makedirs(S, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath="%s/leger/%s.glb" % (D, M), merge_vertices=True); o = [x for x in bpy.data.objects if x.type == "MESH"][0]
def webp(m, n): m.resize((T, T), Image.LANCZOS).save("%s/%s_%s.webp" % (S, NOM, n), quality=86, method=6); print("[jeu]", NOM, n, os.path.getsize("%s/%s_%s.webp" % (S, NOM, n)) // 1024, "Ko")
for i in bpy.data.images:
    if i.size[0]: p = np.empty(i.size[0] * i.size[1] * 4, "f"); i.pixels.foreach_get(p); webp(Image.fromarray((np.clip(p.reshape(i.size[1], i.size[0], 4)[::-1, :, :3], 0, 1) * 255 + .5).astype("u1")), "couleur" if i.colorspace_settings.name == "sRGB" else "relief")
if os.path.exists("%s/%s_o.png" % (S, M)): T //= 2; webp(Image.open("%s/%s_o.png" % (S, M)).convert("RGB"), "ombre")
o.data.materials.clear(); bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o; o.name = o.data.name = NOEUD; bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM"); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
f = "%s/%s.glb" % (S, NOM); bpy.ops.export_scene.gltf(filepath=f, use_selection=True, export_format="GLB", export_animations=False, export_materials="NONE"); print("[jeu]", NOM, len(o.data.polygons), "triangles", os.path.getsize(f) // 1024, "Ko", "UV" if o.data.uv_layers else "SANS UV", [tuple(round(c, 1) for c in b) for b in (o.bound_box[0], o.bound_box[6])])
