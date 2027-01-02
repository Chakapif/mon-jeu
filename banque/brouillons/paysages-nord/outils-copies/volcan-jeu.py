# volcan-jeu.py : le volcan lointain pour le jeu ; un maillage nu, deux images webp, et la planche de bouffées de sa fumée
import bpy, os, numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
D = os.path.expandvars("$JEU/agents/nature"); S = D + "/jeu"; os.makedirs(S, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=D + "/leger/volcan-saint-helens.glb", merge_vertices=True)
o = [x for x in bpy.data.objects if x.type == "MESH"][0]
for i in bpy.data.images:
    if not i.size[0]: continue
    n = "relief" if i.colorspace_settings.name != "sRGB" else "couleur"
    p = np.empty(i.size[0] * i.size[1] * 4, "f"); i.pixels.foreach_get(p); p = (np.clip(p.reshape(i.size[1], i.size[0], 4)[::-1, :, :3], 0, 1) * 255 + .5).astype("u1")
    f = "%s/volcan_%s.webp" % (S, n); Image.fromarray(p).resize((1024, 1024), Image.LANCZOS).save(f, quality=86, method=6); print("[volcan]", n, os.path.getsize(f) // 1024, "Ko")
o.data.materials.clear(); bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o; o.name = o.data.name = "Volcan"
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM"); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
# le relevé est carré : ses bords descendent jusqu'à zéro, sur un contour irrégulier
c = np.empty(len(o.data.vertices) * 3, "f"); o.data.vertices.foreach_get("co", c); c = c.reshape(-1, 3); an = np.arctan2(c[:, 1], c[:, 0])
r = np.hypot(c[:, 0], c[:, 1]) / 600 * (1 + .05 * np.sin(3 * an + 1) + .04 * np.sin(7 * an + 2) + .025 * np.sin(13 * an))
t = np.clip((1.0 - r) / .3, 0, 1); c[:, 2] *= t * t * (3 - 2 * t); o.data.vertices.foreach_set("co", c.ravel()); o.data.update()
k = int(c[:, 2].argmax()); d = np.hypot(c[:, 0], c[:, 1]) < 120; j = np.flatnonzero(d)[int(c[d, 2].argmin())]; print("[volcan] sommet", c[k].round(), "fond du cratère", c[j].round())
m = o.modifiers.new("r", "DECIMATE"); m.ratio = 3000 / len(o.data.polygons); m.use_collapse_triangulate = True; bpy.ops.object.modifier_apply(modifier="r"); o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
bpy.ops.export_scene.gltf(filepath=S + "/volcan.glb", use_selection=True, export_format="GLB", export_animations=False, export_materials="NONE")
print("[volcan]", len(o.data.polygons), "triangles", os.path.getsize(S + "/volcan.glb") // 1024, "Ko")
# quatre bouffées en damier : gris dans la couleur, contour rongé dans l'alpha
h = np.random.default_rng(5); N = 256; P = np.zeros((2 * N, 2 * N, 4), "f"); y, x = np.mgrid[0:N, 0:N]; R = np.hypot(x - N / 2 + .5, y - N / 2 + .5) / (N / 2)
pas = lambda a, b, v: (lambda u: u * u * (3 - 2 * u))(np.clip((v - a) / (b - a), 0, 1))
for q in range(4):
    v = sum(gaussian_filter(h.standard_normal((N, N)), s, mode="wrap") * s * f for s, f in ((26, 1), (13, .55), (6.5, .3), (3.2, .17), (1.6, .09))); v = v / np.abs(v).max()
    a = pas(1.0, .25, R + v * .6) * pas(1.0, .8, R); g = np.clip(.72 + v * .75, .3, 1)
    P[q // 2 * N:(q // 2 + 1) * N, q % 2 * N:(q % 2 + 1) * N] = np.dstack([g, g, g, a])
f = S + "/fumee_bouffees.webp"; Image.fromarray((P * 255 + .5).astype("u1"), "RGBA").save(f, quality=88, method=6, exact=True); print("[volcan] bouffées", os.path.getsize(f) // 1024, "Ko")
