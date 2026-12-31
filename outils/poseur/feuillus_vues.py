# feuillus_vues.py (Blender 4.5) : les feuillus de Poly Haven (feuilles modelées une à une, plus d'un million de
# triangles) photographiés en panneaux. Les feuilles sont rangées en touffes ; chaque touffe est vue le
# long de ses trois axes (trois panneaux croisés). Le tronc est allégé, deux fois. Sort, dans <travail>/<nom>/ :
# carte_<k>.png, loin_<v>.png, cartes.json, tronc.npz. Le modèle du jeu est fait ensuite par feuillus.py.
#   blender -b -P feuillus_vues.py -- <dossier Poly Haven> <travail> <nom> <slug> <touffes> <triangles> <léger>
import bpy, sys, os, json, math
import numpy as np
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
PH, TRAVAIL, NOM, SLUG, K, TRI, TRI_LEGER = a[0], a[1], a[2], a[3], int(a[4]), int(a[5]), int(a[6])
D = 220.0  # points par mètre (natif) des photos ; feuillus.py les réduit pour tenir dans l'image
SORTIE = os.path.join(TRAVAIL, NOM); os.makedirs(SORTIE, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=os.path.join(PH, SLUG, SLUG + "_1k.gltf"))
o = [x for x in sc.objects if x.type == "MESH"][0]
bpy.context.view_layer.objects.active = o; o.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="MATERIAL"); bpy.ops.object.mode_set(mode="OBJECT")
parts = {}
for x in sc.objects:
    if x.type == "MESH":
        n = x.data.materials[0].name
        parts["feuilles" if n.endswith("leaves") else "branches" if "branch" in n else "tronc"] = x

def centres(ob):
    c = np.empty(len(ob.data.polygons) * 3, np.float32); ob.data.polygons.foreach_get("center", c); return c.reshape(-1, 3)

def sommets(ob):
    c = np.empty(len(ob.data.vertices) * 3, np.float32); ob.data.vertices.foreach_get("co", c); return c.reshape(-1, 3)

# Le pied : le centre du tronc à moins de 30 cm du sol, la hauteur 0 au plus bas du tronc.
T = sommets(parts["tronc"]); bas = T[:, 2].min(); pied = T[T[:, 2] < bas + 0.3][:, :2].mean(0)
decale = Vector((-pied[0], -pied[1], -bas))
for x in parts.values():
    x.data.transform(Matrix.Translation(decale)); x.data.update()

# Touffes : k-moyennes sur le centre des feuilles (un échantillon, puis tout le monde à la plus proche).
FC = centres(parts["feuilles"]); rng = np.random.default_rng(7)
ech = FC[rng.choice(len(FC), min(60000, len(FC)), replace=False)]
C = ech[rng.choice(len(ech), K, replace=False)]
for _ in range(40):
    lab = ((ech[:, None, :] - C[None]) ** 2).sum(2).argmin(1)
    C = np.array([ech[lab == k].mean(0) if (lab == k).any() else C[k] for k in range(K)])
def ranger(P):
    out = np.empty(len(P), np.int32)
    for i in range(0, len(P), 200000):
        out[i:i + 200000] = ((P[i:i + 200000, None, :] - C[None]) ** 2).sum(2).argmin(1)
    return out
LF = ranger(FC)
LB = ranger(centres(parts["branches"])) if "branches" in parts else None

def couper(ob, lab, prefixe):
    # une maille par touffe, faite directement (sommets, coins, faces, uv) : rapide, même sur un million de faces
    me = ob.data; npo = len(me.polygons)
    ls = np.empty(npo, np.int32); me.polygons.foreach_get("loop_start", ls)
    lt = np.empty(npo, np.int32); me.polygons.foreach_get("loop_total", lt)
    vi = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", vi)
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    co = sommets(ob); r = {}
    for k in range(K):
        f = np.where(lab == k)[0]
        if not len(f): continue
        t = lt[f]; deb = np.repeat(ls[f], t) + (np.arange(t.sum()) - np.repeat(np.cumsum(t) - t, t))
        v, nv = np.unique(vi[deb], return_inverse=True)
        m = bpy.data.meshes.new("%s_%d" % (prefixe, k))
        m.vertices.add(len(v)); m.vertices.foreach_set("co", co[v].ravel())
        m.loops.add(len(deb)); m.loops.foreach_set("vertex_index", nv.astype(np.int32))
        m.polygons.add(len(f)); m.polygons.foreach_set("loop_start", (np.cumsum(t) - t).astype(np.int32)); m.polygons.foreach_set("loop_total", t)
        m.uv_layers.new().data.foreach_set("uv", uv[deb].ravel()); m.materials.append(me.materials[0])
        m.update(); x = bpy.data.objects.new(m.name, m); sc.collection.objects.link(x); r[k] = x
    ob.hide_render = True
    print("COUPE", prefixe, len(r), np.bincount(lab, minlength=K).tolist())
    return r
TF = couper(parts["feuilles"], LF, "f")
TB = couper(parts["branches"], LB, "b") if LB is not None else {}

# Rendu : couleur des feuilles sous un ciel blanc égal (l'ombre entre les feuilles reste), fond transparent.
sc.render.engine = "CYCLES"; sc.cycles.samples = 24; sc.cycles.use_denoising = False
sc.render.film_transparent = True; sc.view_settings.view_transform = "Standard"
sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"
w = bpy.data.worlds.new("ciel"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
for m in bpy.data.materials:
    if m.use_nodes and "Principled BSDF" in m.node_tree.nodes:
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Roughness"].default_value = 1.0
        for nom_in in ("Specular IOR Level", "Metallic"):
            if nom_in in b.inputs:
                for l in list(b.inputs[nom_in].links): m.node_tree.links.remove(l)
                b.inputs[nom_in].default_value = 0.0
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"

def montrer(obs):
    vis = set(obs)
    for x in sc.objects:
        if x.type == "MESH": x.hide_render = x not in vis

def photo(obs, P, centre, n, u, v, fichier, marge=1.04, bords=(0.3, 99.7)):
    # P : points de ce qu'on photographie ; n vers l'appareil, u à droite, v en haut
    pu, pv = (P - centre) @ u, (P - centre) @ v
    u0, u1 = np.percentile(pu, bords); v0, v1 = np.percentile(pv, bords)
    lu, lv = (u1 - u0) * marge, (v1 - v0) * marge; mc = centre + u * (u0 + u1) / 2 + v * (v0 + v1) / 2
    prof = np.abs((P - centre) @ n).max() + 2
    cam.location = Vector(mc + n * prof); cam.data.clip_end = prof * 2 + 2
    cam.rotation_euler = Matrix((Vector(u), Vector(v), Vector(n))).transposed().to_euler()
    cam.data.ortho_scale = max(lu, lv)
    sc.render.resolution_x = max(8, int(lu * D)); sc.render.resolution_y = max(8, int(lv * D))
    montrer(obs); sc.render.filepath = fichier; bpy.ops.render.render(write_still=True)
    return dict(centre=[float(x) for x in mc], u=[float(x) for x in u], v=[float(x) for x in v], n=[float(x) for x in n],
                lu=float(lu), lv=float(lv))

cartes = []
for k in range(K):
    P = FC[LF == k]; c = P.mean(0)
    val, vec = np.linalg.eigh(np.cov((P - c).T))
    for j in range(3):
        n = vec[:, j]
        # n tourné vers le dehors de l'arbre (ou vers le haut) ; v le plus vertical possible
        dehors = np.array([c[0], c[1], 0.0]) + np.array([0, 0, 0.3])
        if n @ dehors < 0: n = -n
        haut = np.array([0, 0, 1.0]) if abs(n[2]) < 0.9 else np.array([0, 1.0, 0])
        v = haut - n * (haut @ n); v /= np.linalg.norm(v); u = np.cross(v, n)
        obs = [TF[k]] + ([TB[k]] if k in TB else [])
        d = photo(obs, P, c, n, u, v, os.path.join(SORTIE, "carte_%d_%d.png" % (k, j)))
        d.update(touffe=k, axe=j, poids=float(val[j]), nb=int(len(P)))
        cartes.append(d)

# Deux panneaux pour le loin : l'arbre entier, de face et de côté.
tout = list(TF.values()) + list(TB.values()) + [parts["tronc"]]
PT = np.r_[sommets(parts["tronc"]), FC]
loin = []
for i, (n, u) in enumerate(((np.array([0, -1.0, 0]), np.array([1.0, 0, 0])), (np.array([1.0, 0, 0]), np.array([0, 1.0, 0])))):
    d = photo(tout, PT, np.zeros(3), n, u, np.array([0, 0, 1.0]), os.path.join(SORTIE, "loin_%d.png" % i), 1.03, (0, 100))
    loin.append(d)

# Le tronc (et ses grosses branches) : soudé puis allégé, en deux versions.
def alleger(nb):
    t = parts["tronc"].copy(); t.data = parts["tronc"].data.copy(); sc.collection.objects.link(t)
    for x in sc.objects: x.select_set(False)
    bpy.context.view_layer.objects.active = t; t.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.remove_doubles(threshold=0.0005)
    bpy.ops.mesh.quads_convert_to_tris(); bpy.ops.object.mode_set(mode="OBJECT")
    m = t.modifiers.new("d", "DECIMATE"); m.ratio = min(1.0, nb / max(1, len(t.data.polygons)))
    bpy.ops.object.modifier_apply(modifier="d")
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.quads_convert_to_tris(); bpy.ops.object.mode_set(mode="OBJECT")
    me = t.data; me.calc_loop_triangles()
    nt = len(me.loop_triangles); li = np.empty(nt * 3, np.int32); me.loop_triangles.foreach_get("loops", li)
    vi = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", vi)
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    no = np.empty(len(me.loops) * 3, np.float32); me.corner_normals.foreach_get("vector", no); no = no.reshape(-1, 3)
    co = sommets(t)
    return co[vi[li]], no[li], uv[li]
P1, N1, U1 = alleger(TRI); P2, N2, U2 = alleger(TRI_LEGER)
np.savez(os.path.join(SORTIE, "tronc.npz"), P=P1, N=N1, UV=U1, P_leger=P2, N_leger=N2, UV_leger=U2)
json.dump(dict(cartes=cartes, loin=loin, centres=C.tolist(), haut=float(PT[:, 2].max()), D=D,
               ecorce=os.path.join(PH, SLUG, "textures", SLUG + "_diff_1k.jpg")),
          open(os.path.join(SORTIE, "cartes.json"), "w"), indent=1)
print("FEUILLU", NOM, "touffes", K, "cartes", len(cartes), "tronc", len(P1) // 3, len(P2) // 3, "haut %.2f" % PT[:, 2].max())
