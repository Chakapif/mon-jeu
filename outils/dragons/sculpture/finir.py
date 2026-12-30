"""La bête du jeu : maillage léger, textures cuites, squelette, gestes, GLB."""
import math, os
import numpy as np
import bpy
from mathutils import Matrix, Vector, Quaternion
from scipy.spatial import cKDTree
from moteur import *


def aire2(t):
    a, b = t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]
    return round(float(np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]).sum() / 2), 2)


MORCEAUX = ("tete", "cou", "corps", "pattes", "queue")


def morceaux(B, VV, FF, src, tete):
    """Le morceau de chaque face légère : la tête (et tout ce qui va dans sa texture), puis le long du corps."""
    c = VV[FF].mean(1)
    X, Y, Z = c.astype("f4").T
    out = np.full(len(FF), "corps", "<U6")
    i, v, a = B.corps.repere(Y, Z)
    u = i / len(B.corps.A)
    loin = B.corps(X, Y, Z) > .25
    out[u < .28] = "cou"
    out[u >= .60] = "queue"
    out[loin & (Z < 3.3) & (np.abs(X) > .9) & (u >= .2) & (u < .62)] = "pattes"
    out[tete] = "tete"
    return out


def tout(g):
    B, nom, SORTIE, objet, lin = g["B"], g["nom"], g["SORTIE"], g["objet"], g["lin"]
    W, F = g.get("W"), g.get("F")
    etape, CACHE = g.get("ETAPE", "tout"), g.get("CACHE", "")      # cuisson par morceaux : voir fabrique.py
    sc = bpy.context.scene
    T_CORPS, T_TETE = getattr(B, "textures", (4096, 2048)) if "TEX" not in os.environ else (int(os.environ["TEX"]),) * 2
    NB = getattr(B, "triangles", 42000)
    if etape in ("cuire", "achever"):
        d = np.load(CACHE + "/leger.npz", allow_pickle=False)
        VV, FF, src, tete, uv, nor = (d[x] for x in ("VV", "FF", "src", "tete", "uv", "nor"))
        n1, n2 = int(d["n1"]), int(d["n2"])
        V1, V2, O2 = VV[:n1], VV[n1:n1 + n2], [str(x) for x in d["O2"]]
        if etape == "achever":
            bas = objet("bas", VV, FF)
            for n in ("corps", "tete"):
                bas.data.materials.append(bpy.data.materials.new(n))
            bas.data.polygons.foreach_set("material_index", tete.astype("i4"))
            bas.data.uv_layers.new(name="UV"); bas.data.uv_layers[0].data.foreach_set("uv", uv.ravel())
    else:
        # ---- 1. peau légère
        o = objet("leger", W, F)
        md = o.modifiers.new("d", "DECIMATE"); md.ratio = NB / len(F); md.use_collapse_triangulate = True
        me = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
        V1 = np.empty(len(me.vertices) * 3, "f4"); me.vertices.foreach_get("co", V1); V1 = V1.reshape(-1, 3)
        me.calc_loop_triangles()
        F1 = np.empty(len(me.loop_triangles) * 3, "i4"); me.loop_triangles.foreach_get("vertices", F1); F1 = F1.reshape(-1, 3)
        o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh_clear()
        bpy.data.objects.remove(o)
        V2, F2, M2, O2, _ = g["pc"].maille(False)
        # yeux légers
        V3, F3 = [], []
        c, r = np.array(B.oeil[0], float), B.oeil[1]
        d = np.array(B.oeil[2], float); d /= np.linalg.norm(d)
        for s in (1, -1):
            z = d * [s, 1, 1]; x = np.cross([0, 0, 1.], z); x /= np.linalg.norm(x); y = np.cross(z, x)
            nu, nv = 16, 9
            a = np.linspace(0, 1.9, nv); b = np.arange(nu) / nu * 2 * math.pi
            P = np.stack([np.sin(a)[:, None] * np.cos(b), np.sin(a)[:, None] * np.sin(b), np.repeat(np.cos(a)[:, None], nu, 1)], -1).reshape(-1, 3)
            P = P[:, :1] * x + P[:, 1:2] * y + P[:, 2:] * z
            i, j = np.meshgrid(np.arange(nv - 1), np.arange(nu), indexing="ij")
            q = np.stack([i * nu + j, (i + 1) * nu + j, (i + 1) * nu + (j + 1) % nu, i * nu + (j + 1) % nu], -1).reshape(-1, 4)
            f = np.r_[q[:, [0, 1, 2]], q[:, [0, 2, 3]]]
            f = f[(np.linalg.norm(np.cross(P[f[:, 1]] - P[f[:, 0]], P[f[:, 2]] - P[f[:, 0]]), axis=1) > 1e-7)]
            F3.append(f + len(V3) * len(P)); V3.append(c * [s, 1, 1] + r * P)
        V3, F3 = np.concatenate(V3), np.concatenate(F3)
        aire = np.linalg.norm(np.cross(V1[F1[:, 1]] - V1[F1[:, 0]], V1[F1[:, 2]] - V1[F1[:, 0]]), axis=1)
        F1 = F1[aire > 1e-8]
        VV = np.r_[V1, V2, V3]
        FF = np.r_[F1, F2 + len(V1), F3 + len(V1) + len(V2)]
        src = np.r_[np.zeros(len(F1), int), np.ones(len(F2), int), np.full(len(F3), 2)]
        dire("léger :", len(FF), "triangles, dont peau", len(F1))
        # ---- 2. dépliage : une texture pour le corps, une pour la tête et les cornes
        tete = (VV[FF][:, :, 1].mean(1) < B.y_tete)
        tete |= (src > 0) & (VV[FF][:, :, 1].mean(1) < B.y_tete + 3)
        bas = objet("bas", VV, FF)
        for n in ("corps", "tete"):
            bas.data.materials.append(bpy.data.materials.new(n))
        bas.data.polygons.foreach_set("material_index", tete.astype("i4"))
        bas.data.uv_layers.new(name="UV")
        bpy.context.view_layer.objects.active = bas; bas.select_set(True)
        assert len(bas.data.polygons) == len(FF), "des faces ont disparu"
        for k in (0, 1):
            bpy.ops.object.mode_set(mode="OBJECT")
            bas.data.polygons.foreach_set("select", tete == bool(k))
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.context.tool_settings.mesh_select_mode = (False, False, True)
            bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.0, area_weight=.4, scale_to_bounds=False)
            bpy.ops.uv.select_all(action="SELECT")
            bpy.ops.uv.average_islands_scale()
            bpy.ops.uv.pack_islands(margin_method="FRACTION", margin=.0016 if k == 0 else .0025, rotate=True)
        bpy.ops.object.mode_set(mode="OBJECT")
        uv = np.empty(len(FF) * 6, "f4"); bas.data.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 3, 2)
        nor = np.empty(len(bas.data.vertices) * 3, "f4"); bas.data.vertex_normals.foreach_get("vector", nor); nor = nor.reshape(-1, 3)
        dire("déplié ; place occupée", [aire2(uv[m]) for m in (~tete, tete)])
        if etape == "preparer":
            np.savez(CACHE + "/leger.npz", VV=VV, FF=FF, src=src, tete=tete, uv=uv, nor=nor, n1=len(V1), n2=len(V2), O2=np.array(O2))
            dire("léger enregistré")
            return
    if etape == "achever":
        IM = {}
        for k, T in ((0, T_CORPS), (1, T_TETE)):
            for quoi in ("coul", "norm", "rug", "ao"):
                A = np.zeros((T, T, 4), "f4")
                for f in sorted(os.listdir(CACHE)):
                    if f.startswith("cuit-") and f.endswith("-%d-%s.npz" % (k, quoi)):
                        q = np.load(CACHE + "/" + f)
                        A.reshape(-1, 4)[q["i"]] = np.c_[q["v"].astype("f4"), np.ones(len(q["i"]), "f4")]
                IM[k, quoi] = A
        dire("morceaux réunis")
    else:
        # ---- 3. cuisson, pièce par pièce pour que les dents ne marquent pas la gencive
        sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"
        choix = np.ones(len(FF), bool)
        K0, R0 = g["K"], g["rug"]
        if etape == "cuire":            # un seul morceau, et la peau fine autour de lui (assez pour l'ombre portée)
            choix = morceaux(g["B"], VV, FF, src, tete) == g["MORCEAU"]
            c = VV[FF[choix]].reshape(-1, 3)
            bas_, haut_ = c.min(0) - 1.0, c.max(0) + 1.0
            dedans = np.all((W >= bas_) & (W <= haut_), 1)
            gf = dedans[F].any(1)
            u, inv = np.unique(F[gf], return_inverse=True)
            W, F, K0, R0 = W[u], inv.reshape(-1, 3), K0[u], R0[u]
            dire("morceau", g["MORCEAU"], ":", int(choix.sum()), "faces légères,", len(F), "faces fines")
        hauts = [objet("h0", W, F, K0, R0), objet("h1", g["hv"], g["hf"], g["hk"], g["hr"]), objet("h2", g["ov"], g["of"], g["ok_"], np.full(len(g["ov"]), getattr(B, "oeil_brillant", .10)))]
        fine = g["matiere_fine"]()

        def emission(attr):
            m = bpy.data.materials.new("e" + attr); m.use_nodes = True
            n, l = m.node_tree.nodes, m.node_tree.links
            n.clear()
            a = n.new("ShaderNodeAttribute"); a.attribute_name = attr
            e = n.new("ShaderNodeEmission"); s = n.new("ShaderNodeOutputMaterial")
            l.new(a.outputs["Color"], e.inputs[0]); l.new(e.outputs[0], s.inputs[0])
            return m
        mats = {"coul": emission("Coul"), "rug": emission("Rug"), "norm": fine, "ao": fine}
        w = bpy.data.worlds.new("w"); sc.world = w
        IM = {}
        for k, T in ((0, T_CORPS), (1, T_TETE)):
            for quoi in ("coul", "norm", "rug", "ao"):
                som = None
                for p in (0, 1, 2):
                    m = (src == p) & (tete == bool(k)) & choix
                    if not m.any():
                        continue
                    f = FF[m]
                    u, inv = np.unique(f, return_inverse=True)
                    # normales : celles de l'objet entier, sinon la coupe corps / tête se verrait
                    b = objet("b", VV[u], inv.reshape(-1, 3))
                    b.data.uv_layers.new(name="UV"); b.data.uv_layers[0].data.foreach_set("uv", uv[m].ravel())
                    im = bpy.data.images.new("im", T, T, alpha=True, float_buffer=True)
                    im.colorspace_settings.name = "Non-Color"
                    im.generated_color = (0, 0, 0, 0)
                    mt = bpy.data.materials.new("b"); mt.use_nodes = True
                    n = mt.node_tree.nodes.new("ShaderNodeTexImage"); n.image = im; mt.node_tree.nodes.active = n
                    b.data.materials.append(mt)
                    h = hauts[p]
                    h.data.materials.clear(); h.data.materials.append(mats[quoi])
                    b.data.normals_split_custom_set_from_vertices(nor[u].tolist())
                    for x in bpy.data.objects:
                        x.select_set(False)
                        x.hide_render = x not in (h, b)
                    h.select_set(True); b.select_set(True); bpy.context.view_layer.objects.active = b
                    sc.cycles.samples = 24 if quoi == "ao" else 1
                    w.light_settings.distance = .9
                    ext = (.07, .02, .02)[p]
                    bpy.ops.object.bake(type={"coul": "EMIT", "rug": "EMIT", "norm": "NORMAL", "ao": "AO"}[quoi], use_selected_to_active=True, cage_extrusion=ext, max_ray_distance=ext * 2.2, margin=0, use_clear=False)
                    A = np.empty(T * T * 4, "f4"); im.pixels.foreach_get(A); A = A.reshape(T, T, 4)
                    som = A if som is None else np.where(A[:, :, 3:] > .5, A, som)
                    bpy.data.objects.remove(b); bpy.data.images.remove(im); bpy.data.materials.remove(mt)
                IM[k, quoi] = som
                dire("cuit", k, quoi)
        if etape == "cuire":
            for (k, quoi), A in IM.items():
                if A is not None:
                    i = np.flatnonzero(A[:, :, 3].ravel() > .5)
                    np.savez_compressed("%s/cuit-%s-%d-%s.npz" % (CACHE, g["MORCEAU"], k, quoi), i=i.astype("i4"), v=A.reshape(-1, 4)[i, :3].astype("f2"))
            dire("morceau cuit :", g["MORCEAU"])
            return
    from PIL import Image
    from scipy.ndimage import distance_transform_edt
    fich = {}
    for k in (0, 1):
        for x in ("coul", "norm", "rug", "ao"):
            A = IM[k, x]
            vide = A[:, :, 3] < .5
            idx = distance_transform_edt(vide, return_distances=False, return_indices=True)
            IM[k, x] = A[idx[0], idx[1]][:, :, :3]
        c = IM[k, "coul"] * (1 - .35 * (1 - IM[k, "ao"][:, :, :1]))
        c = np.where(c <= .0031308, c * 12.92, 1.055 * np.clip(c, 0, 1) ** (1 / 2.4) - .055)
        orm = np.stack([IM[k, "ao"][:, :, 0], IM[k, "rug"][:, :, 0], np.zeros(c.shape[:2])], -1)
        for n, a, q in (("coul", c, 84), ("norm", IM[k, "norm"], 82), ("orm", orm, 78)):
            p = "%s/%s-%s-%s.jpg" % (SORTIE, nom, ("corps", "tete")[k], n)
            Image.fromarray((np.clip(a[::-1], 0, 1) * 255 + .5).astype("u1")).save(p, quality=q, subsampling=0 if n == "norm" else 2)
            fich[k, n] = p
    dire("textures écrites")
    for x in list(bpy.data.objects):
        if x is not bas:
            bpy.data.objects.remove(x)
    bas.hide_render = False
    # ---- 4. matières
    for k, m in enumerate(bas.data.materials):
        m.use_nodes = True
        n, l = m.node_tree.nodes, m.node_tree.links
        b = n["Principled BSDF"]
        def im(q, coul):
            t = n.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(fich[k, q])
            t.image.colorspace_settings.name = "sRGB" if coul else "Non-Color"
            return t
        l.new(im("coul", True).outputs[0], b.inputs["Base Color"])
        t = im("norm", False); u = n.new("ShaderNodeNormalMap"); l.new(t.outputs[0], u.inputs["Color"]); l.new(u.outputs[0], b.inputs["Normal"])
        t = im("orm", False); s = n.new("ShaderNodeSeparateColor"); l.new(t.outputs[0], s.inputs[0])
        l.new(s.outputs["Green"], b.inputs["Roughness"]); l.new(s.outputs["Blue"], b.inputs["Metallic"])
        gr = bpy.data.node_groups.get("glTF Material Output") or bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        if not gr.interface.items_tree:
            gr.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
        gn = n.new("ShaderNodeGroup"); gn.node_tree = gr; l.new(s.outputs["Red"], gn.inputs["Occlusion"])
    # ---- 5. squelette
    os_ = []
    for (n, a, b, r, parent, parts) in B.squelette:
        os_.append((n, a, b, r, parent, parts))
        if n.endswith(".G"):
            mi = lambda p: (-p[0], p[1], p[2])
            os_.append((n[:-2] + ".D", mi(a), mi(b), r, parent[:-2] + ".D" if parent.endswith(".G") else parent, parts))
    # le squelette et les dix gestes du Cethiel actuel, repris tels quels
    avant = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../assets/dragons/cethiel/boss.glb"))
    neufs = [x for x in bpy.data.objects if x not in avant]
    ao = next(x for x in neufs if x.type == "ARMATURE")
    for x in neufs:
        if x.type == "MESH":
            bpy.data.objects.remove(x)
    bpy.context.view_layer.update()
    vrai = lambda n: B.renomme[n[:-2]] + ("_L" if n.endswith(".G") else "_R") if n[-2:] in (".G", ".D") else B.renomme[n]
    for (n, a, b, r, parent, parts) in os_:
        t = ao.matrix_world @ ao.data.bones[vrai(n)].head_local
        assert (t - Vector(a)).length < .05, (n, tuple(t), a)
    # poids : sur une peau grossière, l'os le plus proche de la bonne partie, puis diffusion le long de la peau
    vol = [v for v in B.volumes]
    Vc, Fc = surface(vol, .06)
    noms = sorted({p for p, v in vol})
    D = np.full((len(noms), len(Vc)), 9., "f4")
    X, Y, Z = Vc.astype("f4").T
    for p, v in vol:
        if not getattr(v, "moins", False):
            D[noms.index(p)] = np.minimum(D[noms.index(p)], np.minimum(v(X, Y, Z), v(-X, Y, Z)))
    part = np.array(noms)[D.argmin(0)]
    S = np.full((len(os_), len(Vc)), 99., "f4")
    for j, (n, a, b, r, parent, parts) in enumerate(os_):
        a, b = np.array(a, float), np.array(b, float); v = b - a
        t = np.clip(((Vc - a) @ v) / (v @ v), 0, 1)
        d = np.linalg.norm(Vc - a - t[:, None] * v, axis=1) / r
        ok = np.isin(part, parts)
        if n[-2:] in (".G", ".D"):
            ok &= (Vc[:, 0] * (1 if n.endswith("G") else -1)) > -.02
        S[j] = np.where(ok, d, 99)
    P = np.zeros((len(Vc), len(os_)), "f4"); P[np.arange(len(Vc)), S.argmin(0)] = 1
    P = lisser(Vc, Fc, getattr(B, "diffusion", 26), P)
    _, i = cKDTree(Vc).query(V1, k=4)
    PV = P[i].mean(1)
    seuil = np.sort(PV, 1)[:, -4][:, None]
    PV = np.where((PV >= seuil) & (PV > .02), PV, 0); PV /= PV.sum(1, keepdims=True)
    idx = {x[0]: j for j, x in enumerate(os_)}
    PP = np.zeros((len(VV), len(os_)), "f4"); PP[:len(V1)] = PV
    manque = sorted(set(O2) - set(idx))
    assert not manque, manque
    PP[len(V1) + np.arange(len(V2)), [idx[o] for o in O2]] = 1
    PP[len(V1) + len(V2):, idx["tete"]] = 1
    # une épine suit la peau où elle est plantée
    deb = 0
    for pts, *_r in g["pc"].liste:
        nt, nl = _r[3]
        nb = (nl + 1) * nt + 1
        q = O2[deb]
        if q.startswith(("dos", "cou", "queue")):
            _, j = cKDTree(V1).query(pts[0], k=6)
            PP[len(V1) + deb:len(V1) + deb + nb] = PV[j].mean(0)
        deb += nb
    assert deb == len(V2)
    seuil = np.sort(PP, 1)[:, -4][:, None]
    PP = np.where(PP >= seuil, PP, 0); PP /= PP.sum(1, keepdims=True)
    for j, x in enumerate(os_):
        vg = bas.vertex_groups.new(name=vrai(x[0]))
        for q in np.unique(np.round(PP[:, j], 2)):
            if q > 0:
                vg.add(np.flatnonzero(np.round(PP[:, j], 2) == q).tolist(), float(q), "REPLACE")
    bas.parent = ao; bas.matrix_parent_inverse = ao.matrix_world.inverted()
    bas.modifiers.new("arm", "ARMATURE").object = ao
    bas.name = bas.data.name = "Cethiel"
    dire("peau posée ; gestes :", sorted(t.name for t in ao.animation_data.nla_tracks), ao.animation_data.action)
    f = "%s/%s.glb" % (SORTIE, nom)
    bpy.ops.export_scene.gltf(filepath=f, export_animations=True, export_animation_mode="NLA_TRACKS", export_image_format="JPEG", export_jpeg_quality=90, export_tangents=False, export_yup=True)
    dire("GLB", os.path.getsize(f) // 1000, "Ko ;", len(FF), "triangles ; taille", (VV.max(0) - VV.min(0)).round(2))
    # ---- 7. contrôle des gestes
    if "GESTES" in os.environ:
        g["eclairage"]()
        sc.cycles.samples = 16
        sc.render.film_transparent = False
        bpy.context.scene.render.image_settings.file_format = "JPEG"
        L = []
        acts = {a.name.split("_Armature")[0]: a for a in bpy.data.actions}
        for tr in list(ao.animation_data.nla_tracks):
            tr.mute = True
        for n_, t, az, cible, dist, haut in (("attente", 0, 45, (0, 2.6, 4.6), 32, 5), ("crache", .5, 55, (0, 1.8, 4.6), 33, 6), ("coup_de_pied", .52, 40, (0, 2.2, 4.8), 33, 6), ("charge", .4, 60, (0, 2.2, 4.4), 33, 6), ("recul_tete", .8, 90, (0, 2.8, 4.8), 34, 4), ("mort", 1, 60, (0, 2.2, 3), 34, 14)):
            a = acts[n_]; ao.animation_data.action = a
            if getattr(a, "slots", None):
                ao.animation_data.action_slot = a.slots[0]
            q0, q1 = a.frame_range
            sc.frame_set(round(q0 + t * (q1 - q0)))
            g["photo"]("_g%d.jpg" % len(L), az, cible, dist, haut); L.append("_g%d.jpg" % len(L))
        g["planche"](L, nom + "-gestes.jpg", 3)
        dire("gestes photographiés")
