"""Suite de concretions.py, dans Blender : calcite humide (coulures, fer, ombre des creux) cuite sur un modèle réduit."""
import bpy, json, math, os, sys, time, numpy as np
from mathutils import Vector
D = sys.argv[sys.argv.index("--") + 1]; R = json.load(open(D + "/r.json")); A = os.environ["JEU"] + "/agents/nature"; T0 = time.time()
for d in ("leger", "apercus"): os.makedirs(A + "/" + d, exist_ok=True)
def dire(*m): print("[%s cuisson %4ds]" % (R["nom"], time.time() - T0), *m, flush=True)
bpy.ops.wm.read_factory_settings(use_empty=True); z = np.load(D + "/c.npz"); v, f = z["v"], z["f"]
me = bpy.data.meshes.new("fin"); me.vertices.add(len(v)); me.vertices.foreach_set("co", v.ravel()); me.loops.add(len(f) * 3); me.loops.foreach_set("vertex_index", f.ravel()); me.polygons.add(len(f)); me.polygons.foreach_set("loop_start", np.arange(len(f)) * 3); me.update(calc_edges=True); me.validate(); H = bpy.data.objects.new("fin", me); bpy.context.collection.objects.link(H); bpy.context.view_layer.objects.active = H; H.select_set(True)
if "mousse" in z:  # arbre-geant.py : la forme est déjà lisse ; il donne la mousse et le fond des fentes
    for q in ("mousse", "creux"): H.data.attributes.new(q, "FLOAT", "POINT").data.foreach_set("value", z[q])
else: m = H.modifiers.new("l", "SMOOTH"); m.factor = .5; m.iterations = 3; bpy.ops.object.modifier_apply(modifier="l")
H.data.polygons.foreach_set("use_smooth", [True] * len(H.data.polygons))
S = bpy.context.scene; S.render.engine = "CYCLES"; S.cycles.device = "CPU"; S.render.threads_mode = "FIXED"; S.render.threads = int(os.environ.get("FILS", 4)); S.cycles.samples = 32; S.cycles.use_denoising = False
mt = bpy.data.materials.new("calcite"); mt.use_nodes = True; N, K = mt.node_tree.nodes, mt.node_tree.links; b = N["Principled BSDF"]; co = N.new("ShaderNodeTexCoord")
def bruit(ech, det, rug=.6):
    m = N.new("ShaderNodeMapping"); m.inputs["Scale"].default_value = ech; K.new(co.outputs["Object"], m.inputs[0]); x = N.new("ShaderNodeTexNoise"); x.inputs["Scale"].default_value = 1; x.inputs["Detail"].default_value = det; x.inputs["Roughness"].default_value = rug; K.new(m.outputs[0], x.inputs["Vector"]); return x.outputs[0]
def rampe(e, *pts):
    r = N.new("ShaderNodeValToRGB"); c = r.color_ramp
    while len(c.elements) < len(pts): c.elements.new(.5)
    for i, (p, col) in enumerate(pts): c.elements[i].position = p; c.elements[i].color = (*col, 1)
    K.new(e, r.inputs[0]); return r.outputs[0]
def mele(a, c, f, mode="MIX"):
    x = N.new("ShaderNodeMix"); x.data_type = "RGBA"; x.blend_type = mode; K.new(a, x.inputs[6]); K.new(c, x.inputs[7])
    if isinstance(f, float): x.inputs[0].default_value = f
    else: K.new(f, x.inputs[0])
    return x.outputs[2]
def creux(base):  # ombre des creux
    ao = N.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = R.get("creux", .28); ao.samples = 12; return mele(base, rampe(ao.outputs["AO"], (.12, (.16, .14, .125)), (.85, (1, 1, 1))), R.get("force_creux", .92), "MULTIPLY")
def matiere(q):  # une matière du catalogue, projetée de trois côtés
    m = N.new("ShaderNodeMapping"); e = q.get("etire", [1, 1, 1]); m.inputs["Scale"].default_value = [e[k] / q["motif"] for k in range(3)]; K.new(co.outputs["Object"], m.inputs[0]); S_ = []
    for r in ("couleur", "hauteur"):
        t = N.new("ShaderNodeTexImage"); f = "%s/matieres/%s/%s_%s.jpg" % (A, q["nom"], q["nom"], r)
        if not os.path.exists(f): S_.append(None); continue
        t.image = bpy.data.images.load(f); t.image.colorspace_settings.name = "sRGB" if r == "couleur" else "Non-Color"; t.projection = "BOX"; t.projection_blend = .3; K.new(m.outputs[0], t.inputs[0]); S_.append(t.outputs[0])
    c = N.new("ShaderNodeHueSaturation"); c.inputs["Saturation"].default_value = 1 - q.get("gris", 0); K.new(S_[0], c.inputs["Color"]); x = N.new("ShaderNodeRGB"); x.outputs[0].default_value = (*q.get("teinte", [1, 1, 1]), 1); return mele(c.outputs[0], x.outputs[0], 1., "MULTIPLY"), S_[1]
if "matiere" in R:
    base, ha = matiere(R["matiere"]); tache = rampe(bruit((.35, .35, .35), 6), (.30, (.55, .55, .55)), (.68, (1, 1, 1))); base = mele(base, tache, .7, "MULTIPLY")
    if "couche" in R:  # neige, mousse, cendre : posée sur ce qui regarde le ciel
        q = R["couche"]; c2, _ = matiere(q); ge = N.new("ShaderNodeNewGeometry"); se = N.new("ShaderNodeSeparateXYZ"); K.new(ge.outputs["Normal"], se.inputs[0]); ma = N.new("ShaderNodeMath"); ma.operation = "ADD"; K.new(se.outputs[2], ma.inputs[0]); mu = N.new("ShaderNodeMath"); mu.operation = "MULTIPLY"; mu.inputs[1].default_value = .7; K.new(bruit((1.3, 1.3, 1.3), 6), mu.inputs[0]); K.new(mu.outputs[0], ma.inputs[1]); base = mele(base, c2, rampe(ma.outputs[0], (min(.98, (q.get("seuil", .75) + .35) / 1.7), (0, 0, 0)), (min(1., (q.get("seuil", .75) + .5) / 1.7), (1, 1, 1))))
        ma.use_clamp = False; di = N.new("ShaderNodeMath"); di.operation = "DIVIDE"; di.inputs[1].default_value = 1.7
        for l in [l for l in K if l.from_node == ma]: v = l.to_socket; K.remove(l); K.new(di.outputs[0], v)
        K.new(ma.outputs[0], di.inputs[0])
    if "mousse" in z:
        def lire(q): x = N.new("ShaderNodeAttribute"); x.attribute_name = q; return x.outputs["Fac"]
        base = mele(base, rampe(lire("creux"), (0, (1, 1, 1)), (1, (.30, .27, .25))), 1., "MULTIPLY"); base = mele(base, matiere(R["mousse"])[0], lire("mousse"))
    K.new(creux(base), b.inputs["Base Color"]); bu = N.new("ShaderNodeBump"); bu.inputs["Strength"].default_value = R["matiere"].get("force", .7); bu.inputs["Distance"].default_value = R["matiere"].get("relief", .05)
    if ha: K.new(ha, bu.inputs["Height"]); K.new(bu.outputs[0], b.inputs["Normal"])
else:
    T = R.get("teintes", [[.115, .10, .085], [.25, .225, .19], [.40, .37, .32]]); base = rampe(bruit((9, 9, 1.1), 7), (.30, T[0]), (.5, T[1]), (.72, T[2])); fer = rampe(bruit((3, 3, .7), 5), (0, (.20, .115, .055)), (1, (.27, .17, .09))); base = mele(base, fer, rampe(bruit((1.7, 1.7, .5), 6), (.52, (0, 0, 0)), (.70, (.75, .75, .75))))
    base = mele(base, rampe(bruit((26, 26, 26), 5), (.35, (.62, .62, .62)), (.65, (1, 1, 1))), .8, "MULTIPLY"); ao = N.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = .28; ao.samples = 12; base = mele(base, rampe(ao.outputs["AO"], (.12, (.16, .13, .11)), (.85, (1, 1, 1))), .92, "MULTIPLY"); K.new(base, b.inputs["Base Color"])
    bu = N.new("ShaderNodeBump"); bu.inputs["Strength"].default_value = .55; bu.inputs["Distance"].default_value = .012; K.new(bruit((55, 55, 30), 6, .65), bu.inputs["Height"]); K.new(bu.outputs[0], b.inputs["Normal"])
H.data.materials.append(mt)
L = H.copy(); L.data = H.data.copy(); L.name = R["nom"]; bpy.context.collection.objects.link(L); L.data.materials.clear()
def reduire(n): bpy.ops.object.select_all(action="DESELECT"); L.select_set(True); bpy.context.view_layer.objects.active = L; m = L.modifiers.new("r", "DECIMATE"); m.ratio = min(1, n / len(L.data.polygons)); m.use_collapse_triangulate = True; bpy.ops.object.modifier_apply(modifier="r")
reduire(R.get("tris", 6000)); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=.001); bpy.ops.uv.select_all(action="SELECT"); bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=.003); bpy.ops.object.mode_set(mode="OBJECT"); L.data.polygons.foreach_set("use_smooth", [True] * len(L.data.polygons)); dire("réduit à", len(L.data.polygons))
t = R.get("image", 1024); mt = bpy.data.materials.new(R["nom"]); mt.use_nodes = True; N, K = mt.node_tree.nodes, mt.node_tree.links; b = N["Principled BSDF"]; b.inputs["Roughness"].default_value = R.get("rugosite", .55); L.data.materials.append(mt); mt.use_backface_culling = True; I = {}
for r, coul in (("c", True), ("r", False)):
    i = bpy.data.images.new(R["nom"] + r, t, t, alpha=False); i.colorspace_settings.name = "sRGB" if coul else "Non-Color"; x = N.new("ShaderNodeTexImage"); x.image = i; I[r] = x
    for y in N: y.select = False
    x.select = True; N.active = x; bpy.ops.object.select_all(action="DESELECT"); H.select_set(True); L.select_set(True); bpy.context.view_layer.objects.active = L; k = dict(use_selected_to_active=True, cage_extrusion=max(H.dimensions) * .012, max_ray_distance=max(H.dimensions) * .035, margin=10)
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, **k) if coul else bpy.ops.object.bake(type="NORMAL", **k)
    fi = "%s/%s_%s.jpg" % (D, R["nom"], r); i.filepath_raw = fi; i.file_format = "JPEG"; i.save(quality=88 if coul else 91); j = bpy.data.images.load(fi); j.colorspace_settings.name = i.colorspace_settings.name; x.image = j; dire("cuit", r)
if R.get("occlusion"):  # part du ciel vue de chaque point : le jeu en fait la nuit du dedans
    S.world = bpy.data.worlds.new("o"); S.world.light_settings.distance = R["occlusion"]; S.cycles.samples = 64; i = bpy.data.images.new("o", t // 2, t // 2, alpha=False); i.colorspace_settings.name = "Non-Color"; x = N.new("ShaderNodeTexImage"); x.image = i
    for y in N: y.select = False
    x.select = True; N.active = x; bpy.ops.object.bake(type="AO", **k); i.filepath_raw = "%s/%s_o.png" % (D, R["nom"]); i.file_format = "PNG"; i.save(); os.makedirs(A + "/jeu", exist_ok=True); import shutil; shutil.copy(i.filepath_raw, "%s/jeu/%s_o.png" % (A, R["nom"])); N.remove(x); dire("cuit o")
nm = N.new("ShaderNodeNormalMap"); K.new(I["c"].outputs[0], b.inputs["Base Color"]); K.new(I["r"].outputs[0], nm.inputs["Color"]); K.new(nm.outputs[0], b.inputs["Normal"]); bpy.data.objects.remove(H)
def sortir(s): bpy.ops.object.select_all(action="DESELECT"); L.select_set(True); f = "%s/leger/%s%s.glb" % (A, R["nom"], s); bpy.ops.export_scene.gltf(filepath=f, use_selection=True, export_format="GLB", export_animations=False); dire("SORTI", f, len(L.data.polygons), "triangles %.2f Mo" % (os.path.getsize(f) / 1e6), "dimensions", [round(x, 2) for x in L.dimensions])
sortir(""); S.world = bpy.data.worlds.new("w"); S.world.use_nodes = True; S.world.node_tree.nodes["Background"].inputs[0].default_value = (.12, .16, .22, 1); S.world.node_tree.nodes["Background"].inputs[1].default_value = .9
a = np.array([p.co[:] for p in L.data.vertices]); lo, hi = a.min(0), a.max(0); T = hi - lo; c = Vector(((lo + hi) / 2).tolist()); cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); bpy.context.collection.objects.link(cam); S.camera = cam; cam.data.lens = 40; r = max(T[2] * 1.5, float(np.hypot(T[0], T[1]))) * .5; v = Vector((.45, -1, -.22 if R["genre"] == "plafond" else .12)).normalized(); cam.location = c + v * r / (18 / 40) * 1.12; cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
for co_, p, e in (((1, .68, .38), (-T[0], -T[1] * 1.5, .3), 120), ((.55, .72, 1), (T[0] * 1.2, T[1] * .6, T[2] * .9), 160)): l = bpy.data.objects.new("l", bpy.data.lights.new("l", "POINT")); l.data.color = co_; l.data.energy = e * r * r * .8; l.data.shadow_soft_size = .15; l.location = p; bpy.context.collection.objects.link(l)
S.render.resolution_x, S.render.resolution_y = 900, 640; S.cycles.samples = 48; S.cycles.use_denoising = True; S.render.image_settings.file_format = "JPEG"; S.render.filepath = "%s/apercus/%s-1.jpg" % (A, R["nom"]); bpy.ops.render.render(write_still=True); dire("aperçu fait")
for n in R.get("loin", []): reduire(n); sortir("-loin")
