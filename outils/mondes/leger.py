"""Allège un scan : maillage réduit, dépliage neuf, couleur et relief d'origine cuits dessus. Sort un .glb et ses versions lointaines.
  SORTIE=<dossier> blender -b -P leger.py -- '<recette json>'
Recette : {"nom", "source" (gltf, glb, fbx, obj ou zip), "tris": 5000, "loin": [800], "image": 1024, "axe": [x,y,z] degrés,
 "boite": [xmin,xmax,ymin,ymax,zmin,zmax] en fractions gardées, "sans": ["morceau"], "garde": ["morceau"], "ilots": 0.02 (jette les petits morceaux),
 "teinte": [r,g,b], "haut": m ou "long": m, "poser": true, "double": false}"""
import bpy, bmesh, json, math, os, sys, time, zipfile, tempfile
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from chemins_surs import verifier_chemins  # noqa: E402
R = json.loads(sys.argv[sys.argv.index("--") + 1]); T0 = time.time()
SORTIE = os.environ["SORTIE"]; os.makedirs(SORTIE, exist_ok=True)
def dire(*m): print("[%s %4ds]" % (R["nom"], time.time() - T0), *m, flush=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
src = os.path.expandvars(R["source"]); racine = os.path.dirname(os.path.abspath(src))
if src.endswith(".zip"):
    d = racine = tempfile.mkdtemp()
    with zipfile.ZipFile(src) as z:
        for x in z.namelist():
            if ".." in x or x.startswith("/"): raise SystemExit("archive refusée")
        z.extractall(d)
    src = next(os.path.join(a, f) for a, _, l in os.walk(d) for f in l if f.lower().endswith((".gltf", ".glb", ".fbx", ".obj")))
e = src.lower().rsplit(".", 1)[1]
if e in ("gltf", "glb"):
    verifier_chemins(src, racine); bpy.ops.import_scene.gltf(filepath=src, merge_vertices=True)
elif e == "fbx": bpy.ops.import_scene.fbx(filepath=src)
else: bpy.ops.wm.obj_import(filepath=src)
M = [o for o in bpy.context.scene.objects if o.type == "MESH"]
dire("morceaux :", ", ".join("%s (%d)" % (o.name, len(o.data.polygons)) for o in M[:30]))
if R.get("garde"): M = [o for o in M if any(o.name.startswith(g) for g in R["garde"])]
M = [o for o in M if not any(o.name.startswith(g) for g in R.get("sans", []))]
for o in list(bpy.context.scene.objects):
    if o not in M and o.type == "MESH": bpy.data.objects.remove(o)
for o in M:
    o.data = o.data.copy() if o.data.users > 1 else o.data
    o.data.transform(o.matrix_world); o.parent = None; o.matrix_world = Matrix()
bpy.ops.object.select_all(action="DESELECT")
for o in M: o.select_set(True)
bpy.context.view_layer.objects.active = M[0]
if len(M) > 1: bpy.ops.object.join()
H = bpy.context.view_layer.objects.active; H.name = "origine"
if R.get("axe"):
    from mathutils import Euler
    H.data.transform(Euler([math.radians(a) for a in R["axe"]]).to_matrix().to_4x4())
def bornes(o):
    import numpy as np
    v = np.empty(len(o.data.vertices) * 3, "f"); o.data.vertices.foreach_get("co", v); v = v.reshape(-1, 3)
    return Vector(v.min(0).tolist()), Vector(v.max(0).tolist())
a, b = bornes(H); dire("dimensions d'origine", [round(x, 2) for x in b - a], len(H.data.polygons), "faces")
bm = bmesh.new(); bm.from_mesh(H.data)
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=(b - a).length * 1e-6)
if R.get("boite"):
    B = R["boite"]; lo = [a[i] + (b - a)[i] * B[2 * i] for i in range(3)]; hi = [a[i] + (b - a)[i] * B[2 * i + 1] for i in range(3)]
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if any(v.co[i] < lo[i] or v.co[i] > hi[i] for i in range(3))], context="VERTS")
if R.get("ilots"):
    bm.verts.ensure_lookup_table(); vu = set(); L = []
    for f in bm.faces:
        if f in vu: continue
        pile, g = [f], []; vu.add(f)
        while pile:
            x = pile.pop(); g.append(x)
            for ed in x.edges:
                for y in ed.link_faces:
                    if y not in vu: vu.add(y); pile.append(y)
        L.append(g)
    m = max(len(g) for g in L); bmesh.ops.delete(bm, geom=[f for g in L if len(g) < m * R["ilots"] for f in g], context="FACES")
    dire(len(L), "îlots, gardés :", sum(len(g) >= m * R["ilots"] for g in L))
bm.to_mesh(H.data); bm.free()
a, b = bornes(H); k = R["haut"] / (b - a).z if R.get("haut") else R["long"] / max((b - a).x, (b - a).y) if R.get("long") else 1
H.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation(-Vector(((a.x + b.x) / 2, (a.y + b.y) / 2, a.z))))
for p in H.data.polygons: p.use_smooth = True
a, b = bornes(H); D = (b - a).length; n0 = len(H.data.polygons)
dire("en jeu", [round(x, 2) for x in b - a], n0, "triangles")

L = H.copy(); L.data = H.data.copy(); L.name = R["nom"]; bpy.context.collection.objects.link(L)
L.data.materials.clear()
while L.data.uv_layers: L.data.uv_layers.remove(L.data.uv_layers[0])
while L.data.color_attributes: L.data.color_attributes.remove(L.data.color_attributes[0])
bpy.ops.object.select_all(action="DESELECT"); L.select_set(True); bpy.context.view_layer.objects.active = L
if L.data.has_custom_normals: bpy.ops.mesh.customdata_custom_splitnormals_clear()
def reduire(o, cible):
    bpy.context.view_layer.objects.active = o
    m = o.modifiers.new("r", "DECIMATE"); m.ratio = min(1, cible / max(1, len(o.data.polygons))); m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="r")
reduire(L, R.get("tris", 5000)); dire("réduit à", len(L.data.polygons))
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.normals_make_consistent(inside=False) if R.get("retourner") else None
bpy.ops.uv.smart_project(angle_limit=math.radians(R.get("angle", 60)), island_margin=0.002, area_weight=0.2)
bpy.ops.uv.select_all(action="SELECT"); bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=0.003)
bpy.ops.object.mode_set(mode="OBJECT")
for p in L.data.polygons: p.use_smooth = True

S = bpy.context.scene; S.render.engine = "CYCLES"; S.cycles.device = "CPU"; S.cycles.samples = R.get("prises", 4)
S.render.threads_mode = "FIXED"; S.render.threads = int(os.environ.get("FILS", 4)); S.cycles.use_denoising = False
t = R.get("image", 1024)
mat = bpy.data.materials.new(R["nom"]); mat.use_nodes = True; N = mat.node_tree.nodes; l = mat.node_tree.links; bsdf = N["Principled BSDF"]
bsdf.inputs["Roughness"].default_value = R.get("rugosite", 0.92); bsdf.inputs["Metallic"].default_value = 0
L.data.materials.append(mat); mat.use_backface_culling = not R.get("double", False)
def image(nom, couleur):
    i = bpy.data.images.new(R["nom"] + "_" + nom, t, t, alpha=False); i.colorspace_settings.name = "sRGB" if couleur else "Non-Color"
    if not couleur: i.generated_color = (0.5, 0.5, 1, 1)
    x = N.new("ShaderNodeTexImage"); x.image = i; return x
# le métal cuit en noir : on l'enlève sur l'origine
for m in H.data.materials:
    if m and m.use_nodes:
        for x in m.node_tree.nodes:
            if x.type == "BSDF_PRINCIPLED":
                for y in list(x.inputs["Metallic"].links): m.node_tree.links.remove(y)
                x.inputs["Metallic"].default_value = 0
def cuire(x, genre, **k):
    for y in N: y.select = False
    x.select = True; N.active = x
    bpy.ops.object.select_all(action="DESELECT"); H.select_set(True); L.select_set(True); bpy.context.view_layer.objects.active = L
    bpy.ops.object.bake(type=genre, use_selected_to_active=True, cage_extrusion=D * R.get("cage", 0.012), max_ray_distance=D * R.get("cage", 0.012) * 2.5, margin=12, **k)
def sans_lumiere(H):  # beaucoup de scans sont « unlit » : la couleur passe par l'émission
    return any(m and m.use_nodes and not any(x.type == "BSDF_PRINCIPLED" for x in m.node_tree.nodes) for m in H.data.materials)
c = image("couleur", True)
if not H.data.materials or not any(H.data.materials) or not H.data.uv_layers and not H.data.color_attributes: dire("ATTENTION : aucune couleur dans le fichier")
if sans_lumiere(H): cuire(c, "EMIT"); dire("couleur lue comme lumière propre")
else: cuire(c, "DIFFUSE", pass_filter={"COLOR"})
import numpy as np
px = np.empty(t * t * 4, "f"); c.image.pixels.foreach_get(px); px = px.reshape(-1, 4)
if R.get("teinte"): px[:, :3] = np.clip(px[:, :3] * np.array(R["teinte"], "f"), 0, 1)
if R.get("gris"): g = px[:, :3].mean(1, keepdims=True); px[:, :3] = px[:, :3] * (1 - R["gris"]) + g * R["gris"]
c.image.pixels.foreach_set(px.ravel()); c.image.update()
dire("couleur cuite, moyenne", [round(float(x), 2) for x in px[:, :3].mean(0)], "noir : %.1f %%" % (100 * float((px[:, :3].max(1) < 0.004).mean())))
r = image("relief", False); cuire(r, "NORMAL", normal_space="TANGENT"); dire("relief cuit")
nm = N.new("ShaderNodeNormalMap"); l.new(r.outputs[0], nm.inputs["Color"]); l.new(nm.outputs[0], bsdf.inputs["Normal"]); l.new(c.outputs[0], bsdf.inputs["Base Color"])
bpy.data.objects.remove(H)
for x, q in ((c, 88), (r, 92)):  # jpg : léger, lu partout
    f = "%s/%s_%s.jpg" % (tempfile.gettempdir(), R["nom"], "c" if x is c else "r"); S.render.image_settings.file_format = "JPEG"; S.render.image_settings.quality = q
    x.image.filepath_raw = f; x.image.file_format = "JPEG"; x.image.save(quality=q); j = bpy.data.images.load(f); j.colorspace_settings.name = x.image.colorspace_settings.name; x.image = j
def sortir(o, suffixe):
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o
    f = "%s/%s%s.glb" % (SORTIE, R["nom"], suffixe)
    bpy.ops.export_scene.gltf(filepath=f, use_selection=True, export_format="GLB", export_image_format="AUTO", export_tangents=False, export_animations=False)
    dire("SORTI", f, len(o.data.polygons), "triangles", "%.2f Mo" % (os.path.getsize(f) / 1e6))
sortir(L, "")
for n in R.get("loin", []): reduire(L, n); sortir(L, "-loin")
