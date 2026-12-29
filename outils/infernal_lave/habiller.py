"""habiller.py fiche.json base.glb sortie : allège un modèle trouvé, lui donne le squelette et les gestes de l'infernal,
et sort deux fichiers, sortie-orange.glb et sortie-vert.glb. TRIS, COTE : finesse."""
import sys, os; ICI = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, ICI)
import bpy, io, json, struct, time
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
from mathutils import Matrix, Quaternion, Vector
from lecture import charger, images
FICHE, BASE, SORTIE = json.load(open(sys.argv[1])), sys.argv[2], sys.argv[3]; TRIS = int(os.environ.get("TRIS", FICHE.get("triangles", 30000))); COTE = int(os.environ.get("COTE", 2048)); T0 = time.time()
V = lambda *a: np.array(a, float)
def dire(*a): print("%5.0f s" % (time.time() - T0), *a, flush=True)
doux = lambda x: np.clip(x, 0, 1) ** 2 * (3 - 2 * np.clip(x, 0, 1))
haut, x = charger(FICHE["fichier"], FICHE.get("tour", 0), FICHE.get("avant")); bpy.context.preferences.edit.use_global_undo = False; dire("lu :", len(x), "points")
if FICHE.get("enlever"):  # pointes et brindilles : ce qui est coloré ET mince, plus les miettes laissées en l'air
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    k = FICHE["enlever"]; m = haut.data; i = images(haut)["Base Color"][0]; a = np.empty(i.size[0] * i.size[1] * 4, "f4"); i.pixels.foreach_get(a); a = a.reshape(i.size[1], i.size[0], 4)[..., :3]
    uv = np.empty(len(m.loops) * 2, "f4"); m.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2) % 1; vi = np.empty(len(m.loops), "i4"); m.loops.foreach_get("vertex_index", vi); c = np.zeros((len(x), 3)); c[vi] = a[(uv[:, 1] * (i.size[1] - 1)).astype(int), (uv[:, 0] * (i.size[0] - 1)).astype(int)]
    vif = (c.max(1) - c.min(1)) / (c.max(1) + .02) > k.get("couleur", .38); g = .012; lo = x.min(0) - .15; q = ((x - lo) / g).astype(int); n = q.max(0) + 14; plein = np.zeros(n, "f4"); plein[tuple(q.T)] = 1; mince = gaussian_filter(plein, .05 / g)[tuple(q.T)]
    parti = (mince < k.get("mince", .045)) | (vif & (mince < k.get("mince_colore", .10))); print("masse autour : centiles 1 5 20 50 =", np.percentile(mince, [1, 5, 20, 50]).round(3))
    # les coutures d'image coupent la peau en deux : on relie par la position pour trouver les vrais morceaux
    _, un = np.unique(np.round(x / .0004).astype("i4"), axis=0, return_inverse=True); un = un.ravel(); e = np.empty(len(m.edges) * 2, "i4"); m.edges.foreach_get("vertices", e); e = e.reshape(-1, 2); e = e[~parti[e].any(1)]; nb, mo_ = connected_components(coo_matrix((np.ones(len(e)), (un[e[:, 0]], un[e[:, 1]])), (un.max() + 1,) * 2)); taille = np.bincount(mo_[un[~parti]], minlength=nb); parti |= taille[mo_[un]] < k.get("miettes", 1500)
    vg = haut.vertex_groups.new(name="garde"); vg.add(np.nonzero(~parti)[0].tolist(), 1., "REPLACE"); mo = haut.modifiers.new("m", "MASK"); mo.vertex_group = "garde"; vieux = haut.data; haut.data = bpy.data.meshes.new_from_object(haut.evaluated_get(bpy.context.evaluated_depsgraph_get())); haut.modifiers.clear(); haut.vertex_groups.clear(); bpy.data.meshes.remove(vieux); m = haut.data; del a, uv, vi, c, plein, mince, e, un
    x = np.empty(len(m.vertices) * 3, "f4"); m.vertices.foreach_get("co", x); x = x.reshape(-1, 3).astype(float); dire("enlevé : %.1f %% des points" % (100 * parti.mean()))
J = {k: V(*v) for k, v in FICHE["articulations"].items()}
for k in [k for k in J if k.endswith(".l")]: J.setdefault(k[:-1] + "r", J[k] * V(-1, 1, 1))

# --- creux de la roche et proximité des articulations, pour allumer un modèle sans feu --------------------
m = haut.data; ar = np.empty(len(m.edges) * 2, "i4"); m.edges.foreach_get("vertices", ar); ar = ar.reshape(-1, 2)
def lisse(y, fois):
    d = np.bincount(ar.ravel(), minlength=len(y)).clip(1)
    for _ in range(fois): y = .5 * y + .5 * np.stack([np.bincount(ar[:, 0], y[ar[:, 1], k], len(y)) + np.bincount(ar[:, 1], y[ar[:, 0], k], len(y)) for k in range(y.shape[1])], 1) / d[:, None]
    return y
nn = np.empty(len(x) * 3, "f4"); m.vertex_normals.foreach_get("vector", nn); nn = nn.reshape(-1, 3)
allumer = FICHE.get("allumer")
if allumer:
    # creux : combien de roche autour du point, comptée dans une grille
    g = .012; lo = x.min(0) - .15; q = ((x - lo) / g).astype(int); n = q.max(0) + 14; plein = np.zeros(n, "f4"); plein[tuple(q.T)] = 1
    def densite(s, dehors): p = ((x + nn * dehors - lo) / g).astype(int); return gaussian_filter(plein, s / g)[tuple(np.clip(p, 0, n - 1).T)]
    c = densite(.03, .035); c = (c - np.percentile(c, 50)) / (np.percentile(c, 98) - np.percentile(c, 50))
    pres = np.zeros(len(x))
    for p, r, f in allumer["foyers"]:
        for s in ((1, -1) if p[0] else (1,)): pres = np.maximum(pres, f * doux(1 - np.linalg.norm(x - V(*p) * V(s, 1, 1), axis=1) / r))
    feu = np.clip((c - allumer.get("seuil", .35)) * 2.2, 0, 1.2) * np.clip(allumer.get("partout", .25) + pres, 0, 1.2); feu = lisse(feu[:, None], 2)[:, 0]
    for ex_, ey_, rx, ry, pente in allumer.get("yeux", []):
        for s in (1, -1):
            dx, dy = x[:, 0] * s - ex_, x[:, 1] - ey_ - pente * (x[:, 0] * s - ex_); pr = (np.abs(dx) < rx) & (np.abs(dy) < ry * 3) & (nn[:, 2] > .1); devant = x[pr, 2].max() if pr.any() else 0; feu = np.maximum(feu, 1.2 * doux((1 - (dx / rx) ** 2 - (dy / ry) ** 2) * 2) * (x[:, 2] > devant - .10) * (nn[:, 2] > 0))
    m.attributes.new("feu", "FLOAT_COLOR", "POINT").data.foreach_set("color", np.repeat(feu[:, None], 4, 1).astype("f4").ravel()); dire("feu placé dans les creux")

ar = None
def memoire(): return "%.1f Go" % (__import__("resource").getrusage(__import__("resource").RUSAGE_SELF).ru_maxrss / 1e6)
# --- le corps léger ------------------------------------------------------------------------------------------
corps = haut.copy(); corps.data = haut.data.copy(); bpy.context.scene.collection.objects.link(corps); corps.data.materials.clear()
for u in [u.name for u in corps.data.uv_layers]: corps.data.uv_layers.remove(corps.data.uv_layers[u])
for a in [a.name for a in corps.data.attributes if a.name in ("feu", "custom_normal")]: corps.data.attributes.remove(corps.data.attributes[a])
def applique(o):
    k = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); o.modifiers.clear(); vieux = o.data; o.data = k; bpy.data.meshes.remove(vieux); return k
def seul(*l):
    bpy.ops.object.select_all(action="DESELECT")
    for o in l: o.select_set(True)
    bpy.context.view_layer.objects.active = l[-1]
if FICHE.get("peau"): mo = corps.modifiers.new("p", "REMESH"); mo.mode = "VOXEL"; mo.voxel_size = FICHE["peau"]; applique(corps)
w = corps.modifiers.new("w", "WELD"); w.merge_threshold = .0004; applique(corps); corps.modifiers.new("t", "TRIANGULATE"); applique(corps); mo = corps.modifiers.new("d", "DECIMATE"); mo.ratio = min(1, TRIS / len(corps.data.polygons)); applique(corps)
corps.data.polygons.foreach_set("use_smooth", np.ones(len(corps.data.polygons), bool)); seul(corps); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.select_all(action="DESELECT"); bpy.ops.mesh.select_non_manifold(extend=False, use_wire=False, use_multi_face=False, use_non_contiguous=False, use_verts=False); bpy.ops.mesh.fill_holes(sides=60); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.quads_convert_to_tris(); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=.0012, area_weight=.3); bpy.ops.object.mode_set(mode="OBJECT"); dire("allégé :", len(corps.data.polygons), "triangles ; mémoire au plus", memoire())

# --- cuisson du grand modèle sur le petit -----------------------------------------------------------------------
S = bpy.context.scene; S.render.engine = "CYCLES"; S.cycles.device = "CPU"; S.cycles.samples = 4; B_ = S.render.bake; B_.use_selected_to_active = True; B_.cage_extrusion = FICHE.get("cage", .02); B_.max_ray_distance = .06; B_.margin = 8
ml = bpy.data.materials.new("bas"); ml.use_nodes = True; ti = ml.node_tree.nodes.new("ShaderNodeTexImage"); ml.node_tree.nodes.active = ti; corps.data.materials.append(ml); mats = [q for q in haut.data.materials if q]
def cuire(nom, genre, entree=None):
    for q in mats:
        t = q.node_tree; o = next(k for k in t.nodes if k.type == "OUTPUT_MATERIAL"); p = next(k for k in t.nodes if k.type == "BSDF_PRINCIPLED")
        if genre == "EMIT":
            e = t.nodes.new("ShaderNodeEmission")
            if entree == "feu": a = t.nodes.new("ShaderNodeAttribute"); a.attribute_name = "feu"; t.links.new(a.outputs["Color"], e.inputs[0])
            elif entree == "grain": t.links.new(t.nodes["grain"].outputs[0], e.inputs[0])
            elif p.inputs[entree].is_linked: t.links.new(p.inputs[entree].links[0].from_socket, e.inputs[0])
            else: d = p.inputs[entree].default_value; e.inputs[0].default_value = tuple(d)[:3] + (1,) if hasattr(d, "__len__") else (d, d, d, 1)
            t.links.new(e.outputs[0], o.inputs[0])
        else: t.links.new(p.outputs[0], o.inputs[0])
    i = bpy.data.images.new(nom, COTE, COTE, float_buffer=True, is_data=True); ti.image = i; seul(haut, corps); bpy.ops.object.bake(type=genre); a = np.empty(COTE * COTE * 4, "f4"); i.pixels.foreach_get(a); ti.image = None; dire("cuit :", nom, memoire()); bpy.data.images.remove(i); return a.reshape(COTE, COTE, 4)[::-1, :, :3].astype(float)
grain_im = bpy.data.images.load(os.path.abspath(os.environ.get("ROCHE", "assets/matieres/roche.webp"))); grain_im.colorspace_settings.name = "Non-Color"
for q in mats:
    t = q.node_tree; p = next(k for k in t.nodes if k.type == "BSDF_PRINCIPLED"); tc, mp, gi, bu = [t.nodes.new(k) for k in ("ShaderNodeTexCoord", "ShaderNodeMapping", "ShaderNodeTexImage", "ShaderNodeBump")]
    gi.name = "grain"; gi.image = grain_im; gi.projection = "BOX"; gi.projection_blend = .3; mp.inputs["Scale"].default_value = (FICHE.get("grain", 2.2),) * 3; bu.inputs["Strength"].default_value = .5; bu.inputs["Distance"].default_value = .006
    t.links.new(tc.outputs["Object"], mp.inputs[0]); t.links.new(mp.outputs[0], gi.inputs[0]); t.links.new(gi.outputs[0], bu.inputs["Height"])
    if p.inputs["Normal"].is_linked: t.links.new(p.inputs["Normal"].links[0].from_socket, bu.inputs["Normal"])
    t.links.new(bu.outputs[0], p.inputs["Normal"])
entrees = images(haut); print({k: [i.name for i in v] for k, v in entrees.items()})
teinte = cuire("teinte", "EMIT", "Base Color"); rug = cuire("rugosite", "EMIT", "Roughness")[..., 0]; normale = cuire("normale", "NORMAL"); grain = cuire("grain", "EMIT", "grain")[..., 0]; grain = np.clip(grain / np.median(grain[grain > .001]), .4, 2.2); lum = lambda c: c @ V(.2126, .7152, .0722)
R, Ve, Bl = np.moveaxis(teinte, -1, 0)
if allumer: chaleur = cuire("feu", "EMIT", "feu")[..., 0]
elif "Emission Color" in entrees and not FICHE.get("feu_dans_la_teinte"): chaleur = lum(cuire("lueur", "EMIT", "Emission Color")) ** .5
else: f = FICHE.get("feu", {}); chaleur = np.clip((R - f.get("vert", 1.6) * Ve - f.get("bleu", .4) * Bl - f.get("seuil", .04)) * f.get("gain", 4.) + np.clip(lum(teinte) - f.get("clair", .35), 0, 1) * 2 * (R > 1.3 * Bl), 0, 1.2)
chaleur = np.clip(chaleur * FICHE.get("chaleur", 1.), 0, 1.2); r = FICHE.get("roche", {})
# la pierre : on enlève le feu peint, on assombrit, on garde le grain
gris = lum(teinte); froid = doux(1 - chaleur * 2.2); pierre = gris[..., None] * (1 - r.get("couleur", .35)) + teinte * r.get("couleur", .35); med = np.median(gris[gris > .001]); pierre = np.clip(pierre / med, 0, 6) ** r.get("contraste", 1.) * grain[..., None] ** r.get("grain", .8) * r.get("clarte", .035) * np.array(r.get("nuance", [1.02, 1, .98])); pierre = pierre * froid[..., None] + .006 * (1 - froid[..., None]); rug = np.clip(rug * .4 + r.get("rugosite", .52), .35, 1)
# un vrai feu : le milieu des coulées plus chaud que leurs bords, et une croûte irrégulière
fin = gaussian_filter(chaleur, 7 * COTE / 2048); chaleur = np.clip((chaleur * .52 + fin * .62) * np.clip(.62 + .42 * gaussian_filter(grain, 1.2 * COTE / 2048), .55, 1.25) * doux(chaleur * 3), 0, 1.2)
flou = sum(gaussian_filter(chaleur, s * COTE / 2048) * f for s, f in ((5, .5), (14, .35), (36, .25)))
FEUX = json.load(open(ICI + "/feux.json")); srgb = lambda c: np.where(c <= .0031308, c * 12.92, 1.055 * np.clip(c, 1e-9, None) ** (1 / 2.4) - .055)
def image(t, q=90): f = io.BytesIO(); Image.fromarray((np.clip(t, 0, 1) * 255 + .5).astype("u1")).save(f, "JPEG", quality=q, subsampling=0); return f.getvalue()
def lave(feu): c = np.array(FEUX[feu]["couleurs"], float); return image(srgb(np.stack([np.interp(chaleur, FEUX["seuils"], c[:, i]) for i in range(3)], -1) + pierre * flou[..., None] * FICHE.get("lueur", 1.2) * np.array(FEUX[feu]["lueur"])))
IMAGES = [("teinte", image(srgb(pierre))), ("normale", image(normale, 92)), ("etat", image(np.stack([np.ones_like(rug), rug, np.zeros_like(rug)], -1), 85))]

# --- le squelette de l'infernal, étiré jusqu'aux articulations du modèle ------------------------------------------
TYPES = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}; NB = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
b = open(BASE, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; G = json.loads(b[20:20 + n]); B = b[28 + n:]
def lire(i): a = G["accessors"][i]; v = G["bufferViews"][a["bufferView"]]; k = NB[a["type"]]; return np.frombuffer(B, TYPES[a["componentType"]], a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k).astype(float)
peau = G["skins"][0]; joints = list(peau["joints"]); noeuds = [dict(q) for q in G["nodes"]]; NOMS = [noeuds[j]["name"] for j in joints]; nid = {q["name"]: i for i, q in enumerate(noeuds)}
MG = {o: np.linalg.inv(q.T) for o, q in zip(NOMS, lire(peau["inverseBindMatrices"]).reshape(-1, 4, 4))}; P0 = {o: q[:3, 3] for o, q in MG.items()}; R0 = {o: q[:3, :3] / np.linalg.norm(q[:3, :3], axis=0) for o, q in MG.items()}
parent = {noeuds[c]["name"]: noeuds[i]["name"] for i in joints for c in noeuds[i].get("children", []) if c in joints}
def vers(a, c): a, c = a / np.linalg.norm(a), c / np.linalg.norm(c); return np.array(Vector(a).rotation_difference(Vector(c)).to_matrix())
PB, RB = {"root": V(0, 0, 0)}, {"root": R0["root"]}; suite = {"upperarm": "lowerarm", "lowerarm": "wrist", "wrist": "hand", "upperleg": "lowerleg", "lowerleg": "foot"}
for o in ("hips", "spine", "chest", "head"): PB[o], RB[o] = J[o], R0[o]
for c in (".l", ".r"):
    for o in ("upperarm", "lowerarm", "wrist", "hand", "upperleg", "lowerleg", "foot"): PB[o + c] = J[o + c]
    for a, e in suite.items(): RB[a + c] = vers(P0[e + c] - P0[a + c], PB[e + c] - PB[a + c]) @ R0[a + c]
    RB["hand" + c] = RB["wrist" + c] @ R0["wrist" + c].T @ R0["hand" + c]; RB["handslot" + c] = RB["hand" + c] @ R0["hand" + c].T @ R0["handslot" + c]; PB["handslot" + c] = PB["hand" + c] + RB["hand" + c] @ R0["hand" + c].T @ (P0["handslot" + c] - P0["hand" + c]) * 1.6
    RB["foot" + c], RB["toes" + c] = R0["foot" + c], R0["toes" + c]; PB["toes" + c] = PB["foot" + c] * V(1, 0, 1) + V(0, .03, .13)
qmat = lambda m_: (lambda q: V(q.x, q.y, q.z, q.w))(Matrix(m_.tolist()).to_quaternion()); T1 = {}; T00 = {}
for o in NOMS:
    if o in parent: p = parent[o]; T1[o] = RB[p].T @ (PB[o] - PB[p]); noeuds[nid[o]].update(translation=T1[o].tolist(), rotation=qmat(RB[p].T @ RB[o]).tolist(), scale=[1, 1, 1]); T00[o] = np.array(G["nodes"][nid[o]]["translation"], float)
jambe = (J["hips"][1] - J["foot.l"][1]) / (P0["hips"][1] - P0["foot.l"][1]); mat = lambda r_, p: np.r_[np.c_[r_, p], [[0, 0, 0, 1]]]; ibm = [np.linalg.inv(mat(RB[o], PB[o])) for o in NOMS]; repos = {}
for c in "lr":
    noeuds.append({"name": "epaule." + c, "translation": (RB["chest"].T @ (PB["upperarm." + c] - PB["chest"])).tolist(), "rotation": qmat(RB["chest"].T).tolist()}); repos[c] = qmat(RB["chest"].T); noeuds[nid["chest"]]["children"] = noeuds[nid["chest"]]["children"] + [len(noeuds) - 1]; joints.append(len(noeuds) - 1); NOMS.append("epaule." + c); ibm.append(np.linalg.inv(mat(np.eye(3), PB["upperarm." + c])))
noeuds[nid["Rig_Infernal"]]["scale"] = [FICHE.get("taille_m", 4.6) / 1.9] * 3  # en vrais mètres
RANG = {o: i for i, o in enumerate(NOMS)}; dire("squelette posé, jambes x%.2f" % jambe)

# --- quel os tient quoi : calcul de Blender, sur une peau simplifiée et fermée ------------------------------------
ecran = corps.copy(); ecran.data = corps.data.copy(); S.collection.objects.link(ecran); mo = ecran.modifiers.new("r", "REMESH"); mo.mode = "VOXEL"; mo.voxel_size = .022; applique(ecran)
ad = bpy.data.armatures.new("a"); ao = bpy.data.objects.new("a", ad); S.collection.objects.link(ao); seul(ao); bpy.ops.object.mode_set(mode="EDIT")
def os_(nom, a, c): e = ad.edit_bones.new(nom); e.head, e.tail = Vector(a), Vector(c)
os_("hips", J["hips"], J["spine"]); os_("spine", J["spine"], J["chest"]); os_("chest", J["chest"], J["chest"] * .3 + J["head"] * .7); os_("head", J["head"], J["head"] + V(*FICHE.get("tete", [0, .2, .05])))
for c, s in ((".l", 1), (".r", -1)):
    e = J["upperarm" + c]; os_("epaule" + c, e + V(-.05 * s, .06, 0), e + V(*FICHE.get("epauliere", [.10, .22, 0])) * V(s, 1, 1)); os_("upperarm" + c, e, J["lowerarm" + c]); os_("lowerarm" + c, J["lowerarm" + c], J["wrist" + c]); os_("hand" + c, J["wrist" + c], J["hand" + c] + (J["hand" + c] - J["wrist" + c]) * 1.2)
    os_("upperleg" + c, J["upperleg" + c], J["lowerleg" + c]); os_("lowerleg" + c, J["lowerleg" + c], J["foot" + c]); os_("foot" + c, J["foot" + c], PB["toes" + c])
bpy.ops.object.mode_set(mode="OBJECT"); seul(ecran, ao); bpy.ops.object.parent_set(type="ARMATURE_AUTO")
W0 = np.zeros((len(ecran.data.vertices), len(NOMS))); gr = {q.index: RANG[q.name] for q in ecran.vertex_groups if q.name in RANG}
for v in ecran.data.vertices:
    for q in v.groups: W0[v.index, gr[q.group]] = q.weight
ex = np.empty(len(W0) * 3, "f4"); ecran.data.vertices.foreach_get("co", ex); ex = ex.reshape(-1, 3); loin = np.full(W0.shape, 9.)
for q in ad.bones: a, c = np.array(q.head_local), np.array(q.tail_local); u = np.clip((ex - a) @ (c - a) / ((c - a) @ (c - a)), 0, 1); loin[:, RANG[q.name]] = np.linalg.norm(ex - a - u[:, None] * (c - a), axis=1)
W0[loin > loin.min(1)[:, None] * 1.8 + .10] = 0; bon = W0.sum(1) > .05; dire("os attribués : %.1f %% de la peau" % (100 * bon.mean()))
assert bon.mean() > .5, "le calcul des poids a échoué"
if not bon.all():  # un morceau que la chaleur n'a pas atteint (bout de doigt détaché) suit l'os le plus proche
    segs = [(RANG[q.name], np.array(q.head_local), np.array(q.tail_local)) for q in ad.bones]; rate = np.nonzero(~bon)[0]; dd = []
    for _, a, c in segs: u = np.clip((ex[rate] - a) @ (c - a) / ((c - a) @ (c - a)), 0, 1); dd.append(np.linalg.norm(ex[rate] - a - u[:, None] * (c - a), axis=1))
    W0[rate] = 0; W0[rate, np.array([q[0] for q in segs])[np.argmin(dd, 0)]] = 1; bon[:] = True
m = corps.data; x = np.empty(len(m.vertices) * 3, "f4"); m.vertices.foreach_get("co", x); x = x.reshape(-1, 3); d, k = cKDTree(ex[bon]).query(x, k=5); p = 1 / (d + .004) ** 2; W = (W0[bon][k] * p[..., None]).sum(1) / p.sum(1)[:, None]; W = W ** FICHE.get("durete", 2.5)
JO = np.argsort(-W, 1)[:, :4]; WE = np.take_along_axis(W, JO, 1); WE /= WE.sum(1, keepdims=True); nn = np.empty(len(x) * 3, "f4"); m.vertex_normals.foreach_get("vector", nn); nn = nn.reshape(-1, 3)

# --- écriture ------------------------------------------------------------------------------------------------------
class Ecrit:
    b, vues, acces = b"", [], []
    def vue(s, o): s.b += b"\0" * (-len(s.b) % 4); s.vues.append({"buffer": 0, "byteOffset": len(s.b), "byteLength": len(o)}); s.b += o; return len(s.vues) - 1
    def acc(s, t, genre, code, bornes=False):
        t = np.asarray(t).astype(TYPES[code]); a = {"bufferView": s.vue(t.tobytes()), "componentType": code, "count": len(t), "type": genre}
        if bornes: a["min"], a["max"] = [np.atleast_1d(q(t, axis=0)).astype(float).tolist() for q in (np.min, np.max)]
        s.acces.append(a); return len(s.acces) - 1
E = Ecrit(); temps = {}
def heure(i):
    if i not in temps: temps[i] = E.acc(lire(i)[:, 0], "SCALAR", 5126, True)
    return temps[i]
f = np.empty(len(m.loops), "i4"); m.loops.foreach_get("vertex_index", f); uv = np.empty(len(m.loops) * 2, "f4"); m.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2); uv[:, 1] = 1 - uv[:, 1]
_, premier, inv = np.unique(np.c_[f, np.round(uv * 65535).astype("i4")], axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); sv = f[premier]
att = {"POSITION": E.acc(x[sv], "VEC3", 5126, True), "NORMAL": E.acc(nn[sv], "VEC3", 5126), "TEXCOORD_0": E.acc(uv[premier], "VEC2", 5126), "JOINTS_0": E.acc(JO[sv], "VEC4", 5121), "WEIGHTS_0": E.acc(WE[sv], "VEC4", 5126)}; tri = E.acc(inv, "SCALAR", 5125)
def qmul(a, c):
    ax, ay, az, aw = np.moveaxis(np.asarray(a, float), -1, 0); bx, by, bz, bw = np.moveaxis(np.asarray(c, float), -1, 0)
    return np.stack([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz], -1)
def serrer(o, q):
    """Ramène les bras vers le corps quand ils pendent ; levés pour frapper, ils ne changent pas."""
    if not o.startswith("upperarm") or not FICHE.get("serrer"): return q
    c = o[-2:]; vrai = np.stack([R0["chest"] @ np.array(Quaternion((k[3], k[0], k[1], k[2])).to_matrix()) for k in q]); axe = (R0[o].T @ (P0["lowerarm" + c] - P0[o])); axe /= np.linalg.norm(axe); bas = -(vrai @ axe)[:, 1]
    a = np.radians(FICHE["serrer"]) * doux((bas + .15) / .5) * (-1 if c == ".l" else 1) / 2; z = R0["chest"].T @ V(0, 0, 1); return qmul(np.c_[np.sin(a)[:, None] * z, np.cos(a)], q)
droit = {o: qmat(RB[parent[o]].T @ RB[o]) for o in NOMS if o in parent}
def redresser(geste, o, v, quoi):
    f = FICHE.get("redresser", {}).get(geste, {}).get("jambes" if o[:-2] in ("upperleg", "lowerleg", "foot", "toes") or (o == "hips" and quoi == "translation") else "dos" if o in ("hips", "spine", "chest", "head") else "", 0)
    if not f: return v
    if quoi == "translation": return v + (T1[o] - v) * f
    c = droit[o]; v = v * np.sign((v @ c)[:, None] + 1e-9); v = v * (1 - f) + c * f; return v / np.linalg.norm(v, axis=1, keepdims=True)
def piste(an, o, quoi):
    for c in an["channels"]:
        if c["target"] == {"node": nid[o], "path": quoi}: q = an["samplers"][c["sampler"]]; return q["input"], serrer(o, lire(q["output"])) if quoi == "rotation" else lire(q["output"])
calme = {c: piste(next(a for a in G["animations"] if a["name"] == "Repos"), "upperarm." + c, "rotation")[1][0] for c in "lr"}; anims = []
for an in G["animations"]:
    ss, cc = [], []
    for c in an["channels"]:
        o, quoi = G["nodes"][c["target"]["node"]]["name"], c["target"]["path"]; q = an["samplers"][c["sampler"]]; v = lire(q["output"])
        if quoi == "rotation": v = serrer(o, v)
        if quoi == "translation" and o in T1: v = T1[o] + (v - T00[o]) * (jambe if o == "hips" else 1)
        if quoi != "scale" and o in T1: v = redresser(an["name"], o, v, quoi)
        if quoi == "translation" and o == "hips": v = v + RB["root"].T @ V(0, FICHE.get("monter", {}).get(an["name"], 0) * 1.9 / FICHE.get("taille_m", 4.6), 0)  # les pieds sur le sol, en mètres
        ss.append({"input": heure(q["input"]), "interpolation": q.get("interpolation", "LINEAR"), "output": E.acc(v, "VEC4" if quoi == "rotation" else "VEC3", 5126)}); cc.append({"sampler": len(ss) - 1, "target": dict(c["target"])})
    for c in "lr":
        t, q = piste(an, "upperarm." + c, "rotation"); e = qmul(q, calme[c] * V(-1, -1, -1, 1)); e = e * np.sign(e[:, 3:] + 1e-9); e = e * .42 + V(0, 0, 0, 1) * .58; e /= np.linalg.norm(e, axis=1, keepdims=True)
        ss.append({"input": heure(t), "interpolation": "LINEAR", "output": E.acc(qmul(e, repos[c]), "VEC4", 5126)}); cc.append({"sampler": len(ss) - 1, "target": {"node": len(noeuds) - 2 + "lr".index(c), "path": "rotation"}})
    anims.append({"name": an["name"], "samplers": ss, "channels": cc})
IB = E.acc(np.stack([q.T.reshape(16) for q in ibm]), "MAT4", 5126); debut = E.b, list(E.vues), list(E.acces); tx = lambda i: {"index": i}
for feu in ("orange", "vert"):
    open(SORTIE + "-feu-%s.jpg" % feu, "wb").write(lave(feu))
    E.b, E.vues, E.acces = debut[0], list(debut[1]), list(debut[2]); ims = [{"name": a, "mimeType": "image/jpeg", "bufferView": E.vue(o)} for a, o in IMAGES + [("lave", lave(feu))]]
    g = {"asset": {"version": "2.0", "generator": "habiller.py", "copyright": FICHE["credit"]}, "extensionsUsed": ["KHR_materials_emissive_strength"], "scene": 0, "scenes": G["scenes"], "nodes": noeuds, "meshes": [{"name": "Infernal", "primitives": [{"attributes": att, "indices": tri, "material": 0}]}], "skins": [{"joints": joints, "inverseBindMatrices": IB, "skeleton": peau["skeleton"]}],
         "materials": [{"name": "infernal", "pbrMetallicRoughness": {"baseColorTexture": tx(0), "metallicRoughnessTexture": tx(2), "metallicFactor": 0., "roughnessFactor": 1.}, "normalTexture": tx(1), "emissiveTexture": tx(3), "emissiveFactor": [1, 1, 1], "extensions": {"KHR_materials_emissive_strength": {"emissiveStrength": FEUX[feu]["force"]}}}],
         "textures": [{"source": i, "sampler": 0} for i in range(4)], "samplers": [{"magFilter": 9729, "minFilter": 9987}], "images": ims, "animations": anims, "accessors": E.acces, "bufferViews": E.vues, "buffers": [{"byteLength": 0}]}
    E.b += b"\0" * (-len(E.b) % 4); g["buffers"][0]["byteLength"] = len(E.b); j = json.dumps(g, separators=(",", ":")).encode(); j += b" " * (-len(j) % 4)
    with open(SORTIE + "-%s.glb" % feu, "wb") as s: s.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(E.b)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(E.b), b"BIN\0") + E.b)
    dire("écrit :", feu, "%.1f Mo" % (len(E.b) / 1e6))
