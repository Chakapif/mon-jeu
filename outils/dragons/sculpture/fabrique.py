"""python3 fabrique.py <bete> forme|tout [finesse]  : fabrique une bête et ses aperçus dans sortie/."""
import importlib, os, sys, json, math
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from moteur import *
import bpy

nom, mode = sys.argv[1], sys.argv[2]
fin = float(sys.argv[3]) if len(sys.argv) > 3 else .02
B = importlib.import_module(nom)
SORTIE = os.path.abspath("sortie")
os.makedirs(SORTIE, exist_ok=True)
rng = np.random.default_rng(11)


def lin(c):
    c = np.asarray(c, float)
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def peau():
    V, F = surface(B.volumes, fin)
    sol = getattr(B, "sol", .03)
    V[:, 2] = np.where(V[:, 2] < sol + .1, sol + np.maximum(V[:, 2] - sol, 0) ** 2 / .2 * 1.0 + np.minimum(V[:, 2] - sol, 0) * 0, V[:, 2]) if sol is not None else V[:, 2]
    N0 = normales(V, F)
    Ns = lisser(V, F, 12, N0)
    Ns /= np.linalg.norm(Ns, axis=1, keepdims=True)
    # parties : quelle pièce est la plus proche
    P = V.astype("f4")
    part = B.zones(V, Ns)          # dictionnaire : gueule (0..1), corne (0..1), ventre (0..1), pli (m)
    # grandes ondulations et asymétrie
    h = bruit(P, .9, 1, 2) * .035 + bruit(P, .33, 2, 2) * .014
    # plis de peau
    if "pli" in part and not getattr(B, "plis_hors_plaques", False):
        h += part["pli"]
    t = np.clip(B.taille(V, Ns), 1.8 * fin, None)
    t = t * np.exp(.35 * bruit(P, .5, 5))
    bord, num, C, tc, Q = ecailles(V, t, rng, B.etire(V, Ns) if hasattr(B, "etire") else None)
    al = np.random.default_rng(3).random((num.max() + 1, 4)).astype("f4")
    dome = 1 - (1 - np.clip(bord * 1.7, 0, 1)) ** 2.6
    q = (Q - C) / tc[:, None]
    arr = q[:, 1]                             # l'écaille se relève vers l'arrière
    trav = np.sqrt(np.clip((q ** 2).sum(1) - (q * Ns).sum(1) ** 2 - q[:, 1] ** 2, 0, None))
    arete = np.clip(1 - trav * 3.2, 0, 1) * pas(.45, .8, part["dos"])      # fine arête au milieu des écailles du dos
    lib = 1 - part["gueule"]
    usee = pas(.15, .5, bruit(P, 1.3, 9, 3))   # plaques de peau usée, cicatrisée
    if hasattr(B, "ecailles_relief"):         # la bête donne elle-même le relief de ses écailles (tuiles qui se chevauchent)
        haut = B.ecailles_relief(V, Ns, part, bord, num, C, tc, Q, al, dome, usee) * lib
    else:
        haut = tc * (.17 * dome * (.7 + .6 * al[num, 0]) + .20 * arr * dome * (.5 + al[num, 1]) + .10 * arete * dome) * lib * (1 - .45 * usee)
    casse = (al[num, 2] < .035) * lib
    haut = haut * (1 - .8 * casse)
    haut += bruit(P, .045, 6, 2) * .0035 * lib
    haut += part["gueule"] * (bruit(P * [1, .35, 1], .12, 8, 2) * .02)
    # plaques d'os
    M = np.zeros(len(V))
    Hp = np.zeros(len(V))
    fond = np.zeros(len(V))
    arbre = cKDTree(V)
    for pl in B.plaques(V, Ns, arbre, rng):
        p, a, L, l, H, crete = pl[:6]
        socle = pl[6] if len(pl) > 6 else getattr(B, "plaque_socle", .30)
        i0 = arbre.query(p)[1]
        c, n = V[i0], Ns[i0]
        a = np.array(a, float) - n * (n @ np.array(a, float))
        a /= np.linalg.norm(a)
        b = np.cross(n, a)
        R = max(L, l) * 1.5
        i = np.array(arbre.query_ball_point(c, R))
        d = V[i] - c
        u, v, w = d @ a / L, d @ b / l, d @ n
        ok = (np.abs(w) < R * .8) & ((Ns[i] @ n) > .0)
        i, u, v = i[ok], u[ok], v[ok]
        g = int(abs(p[0] * 977 + p[1] * 131 + p[2] * 37)) % 1000
        v = v / (1 - .50 * pas(-.1, 1.05, u))           # bouclier : rond devant, pointu derrière
        r = (np.abs(u) ** 2.2 + np.abs(v) ** 2.2) ** (1 / 2.2) * (1 + .10 * bruit(V[i], l * .8, g) + .05 * bruit(V[i], l * .25, g))
        m = pas(1.02, .84, r)
        prof = H * m * (socle + crete * np.clip(1 - np.abs(v), 0, 1) ** .8 * (.25 + 1.0 * pas(-1, .75, u)) + .10 * bruit(V[i], l * .5, g + 3, 3) * (1 - .5 * m))
        pas_mieux = prof <= Hp[i]
        Hp[i] = np.where(pas_mieux, Hp[i], prof)
        M[i] = np.maximum(M[i], m)
        fond[i] = np.maximum(fond[i], pas(1.35, 1.05, r) * pas(.9, 1.04, r))
    os_ = M * (1 - part["gueule"])
    grain = bruit(P, .06, 21, 3)
    fend = np.abs(bruit(P, .34, 31, 2))
    fend = pas(.05, .0, fend) * pas(-.1, .3, bruit(P, 1.1, 33))
    haut = haut * (1 - os_) + os_ * (Hp + grain * getattr(B, "plaque_grain", .008) - fend * .028) + fond * getattr(B, "plaque_bord", -.02) * (1 - os_)
    # cicatrices : longues entailles
    cic = np.zeros(len(V))
    for (p, a, L, l) in getattr(B, "cicatrices", []):
        i0 = arbre.query(p)[1]
        n = Ns[i0]
        a = np.array(a, float) - n * (n @ np.array(a, float)); a /= np.linalg.norm(a)
        b = np.cross(n, a)
        i = np.array(arbre.query_ball_point(V[i0], L))
        d = V[i] - V[i0]
        u, v = d @ a / L, d @ b + .06 * L * np.sin(d @ a / L * 4)
        m = pas(l, l * .25, np.abs(v)) * pas(1, .75, np.abs(u)) * ((Ns[i] @ n) > .2)
        cic[i] = np.maximum(cic[i], m)
    if getattr(B, "plis_hors_plaques", False):          # la peau plisse, pas l'os
        haut += part["pli"] * (1 - .9 * os_)
    if hasattr(B, "cicatrice_bourrelet"):              # cicatrice refermée : un bourrelet lisse, les écailles effacées
        haut = haut * (1 - .9 * cic) + cic * B.cicatrice_bourrelet * (1 - .6 * pas(.75, 1, cic)) * (1 + .3 * bruit(P, .05, 34, 2))
    else:
        haut = haut * (1 - .8 * cic) - cic * .025
    W = V + Ns * (h + haut)[:, None]
    if sol is not None:
        W[:, 2] = np.maximum(W[:, 2], 0)
    # creux et bosses, pour la couleur
    N = normales(W, F)
    lis = lisser(W, F, 14)
    creux = np.einsum("ij,ij->i", lis - W, N)          # >0 dans un creux
    creux = np.clip(creux / .012, -1, 1)
    # ---- couleurs
    c = B.couleurs
    dos = np.clip(part.get("dos", Ns[:, 2] * .5 + .5), 0, 1)[:, None]
    K = lin(c["ventre"]) * (1 - dos) + lin(c["dos"]) * dos
    t1 = pas(-.25, .45, bruit(P, 1.6, 41, 4))[:, None]
    K = K * (1 - .65 * t1) + lin(c["tache"]) * .65 * t1
    K *= (.72 + .56 * al[num, 3])[:, None]
    if hasattr(B, "teinte_ecailles"):        # la bête nuance elle-même ses écailles (bords usés, teintes de grandes zones)
        K = B.teinte_ecailles(K, V, Ns, part, num, al)
    K = K * (1 - .35 * usee[:, None]) + lin(c["usee"]) * .35 * usee[:, None]
    cv = lin(c.get("os_ventre", c["os"]))
    vv = (pas(-.35, -.6, part["r"]) * (np.abs(V[:, 0]) < 1.25))[:, None]
    ko = (lin(c["os"]) * (1 - vv) + cv * vv) * (1 + .35 * bruit(P, .25, 44, 3))[:, None]
    ko = ko * (1 - .5 * pas(0, .5, bruit(P, .7, 45, 3)))[:, None]
    K = K * (1 - os_[:, None]) + ko * os_[:, None]
    K = K * (1 - .6 * cic[:, None]) + lin(c["cicatrice"]) * .6 * cic[:, None]
    g = part["gueule"][:, None]
    K = K * (1 - g) + lin(c["gueule"]) * ((1 + .4 * bruit(P, .1, 46, 2)) * (1 - .85 * part.get("fond", 0)))[:, None] * g
    if "raie" in part:
        K *= (1 - .55 * part["raie"])[:, None]
    K *= np.where(creux > 0, 1 - .72 * creux, 1 - .55 * creux)[:, None]      # creux sombres, arêtes usées claires
    K *= (1 - .35 * fend * os_)[:, None]
    bas = pas(.9, .0, W[:, 2] + bruit(P, .5, 47, 2) * .35)[:, None]           # terre sèche en bas des pattes
    K = K * (1 - .45 * bas) + lin(c["terre"]) * .45 * bas
    mousse = (pas(.15, .55, bruit(P, .8, 48, 4)) * pas(.35, .8, Ns[:, 2]) * pas(-.1, .6, creux) * c.get("mousse_force", 0))[:, None]
    K = K * (1 - mousse) + lin(c.get("mousse", "0")) * mousse if c.get("mousse_force") else K
    rug = .82 - .16 * np.clip(-creux, 0, 1) - .08 * os_ + .06 * bruit(P, .3, 49, 2)
    rug = rug * (1 - part["gueule"]) + .38 * part["gueule"]
    dire("couleurs")
    return V, W, F, np.clip(K, 0, 1), np.clip(rug, 0, 1), part


def piece_couleurs(V, F, M, H):
    c = B.couleurs
    P = V.astype("f4")
    K = np.zeros((len(V), 3))
    rug = np.full(len(V), .55)
    t, st = H[:, 0], H[:, 1]
    for m in np.unique(M):
        i = M == m
        a, b = c[m]
        k = pas(.05, .95, t[i] + .15 * bruit(P[i], .2, 60, 2))[:, None]
        K[i] = lin(a) * (1 - k) + lin(b) * k
        K[i] *= (1 + .22 * np.clip(st[i], -1.6, 1.6) + .25 * bruit(P[i], .07, 61, 3))[:, None]
        rug[i] = {"dent": .35, "corne": .62, "griffe": .5}.get(m, .6)
    return np.clip(K, 0, 1), rug


def objet(nom, V, F, K=None, rug=None, lisse=True):
    me = bpy.data.meshes.new(nom)
    me.vertices.add(len(V)); me.vertices.foreach_set("co", np.asarray(V, "f4").ravel())
    me.loops.add(len(F) * 3); me.loops.foreach_set("vertex_index", np.asarray(F, "i4").ravel())
    me.polygons.add(len(F))
    me.polygons.foreach_set("loop_start", np.arange(len(F), dtype="i4") * 3)
    me.update(calc_edges=True)
    if lisse:
        me.polygons.foreach_set("use_smooth", np.ones(len(F), bool))
    if K is not None:
        a = me.attributes.new("Coul", "FLOAT_COLOR", "POINT")
        a.data.foreach_set("color", np.c_[K, np.ones(len(K))].astype("f4").ravel())
        a = me.attributes.new("Rug", "FLOAT", "POINT")
        a.data.foreach_set("value", np.asarray(rug, "f4"))
    me.validate()
    o = bpy.data.objects.new(nom, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def matiere_fine():
    m = bpy.data.materials.new("fine"); m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    b = n["Principled BSDF"]
    c = n.new("ShaderNodeAttribute"); c.attribute_name = "Coul"
    r = n.new("ShaderNodeAttribute"); r.attribute_name = "Rug"
    l.new(c.outputs["Color"], b.inputs["Base Color"]); l.new(r.outputs["Fac"], b.inputs["Roughness"])
    b.inputs["Specular IOR Level"].default_value = .4
    t = n.new("ShaderNodeTexNoise"); t.inputs["Scale"].default_value = 60; t.inputs["Detail"].default_value = 6
    g = n.new("ShaderNodeNewGeometry"); l.new(g.outputs["Position"], t.inputs["Vector"])
    u = n.new("ShaderNodeBump"); u.inputs["Strength"].default_value = .35; u.inputs["Distance"].default_value = .01
    l.new(t.outputs["Fac"], u.inputs["Height"]); l.new(u.outputs["Normal"], b.inputs["Normal"])
    return m


def oeil(o_os):
    """Deux yeux : boule sombre, iris ambré, pupille fendue. Peints par sommet."""
    c, r = np.array(B.oeil[0], float), B.oeil[1]
    dirn = np.array(B.oeil[2], float); dirn /= np.linalg.norm(dirn)
    VV, FF, KK = [], [], []
    for s in (1, -1):
        nu, nv = (160, 100) if hasattr(B, "oeil_brillant") else (48, 32)
        a = np.linspace(0, math.pi, nv); b = np.arange(nu) / nu * 2 * math.pi
        S = np.stack([np.sin(a)[:, None] * np.cos(b), np.sin(a)[:, None] * np.sin(b), np.repeat(np.cos(a)[:, None], nu, 1)], -1).reshape(-1, 3)
        z = dirn * [s, 1, 1]
        up = np.array([0, 0, 1.]); x = np.cross(up, z); x /= np.linalg.norm(x); y = np.cross(z, x)
        P = S[:, :1] * x + S[:, 1:2] * y + S[:, 2:] * z
        ang = np.arccos(np.clip(S[:, 2], -1, 1))
        rad = 1 + .35 * np.sin(np.arctan2(S[:, 1], S[:, 0]) * 23) * np.sin(np.arctan2(S[:, 1], S[:, 0]) * 7 + 1)
        k = np.where((ang < .85)[:, None], lin(B.couleurs["iris"]) * (np.clip(1.25 - 1.15 * ang, .1, 2) * rad)[:, None], lin((.10, .06, .05)))
        fente = (np.abs(S[:, 0]) < .11 * np.sqrt(np.clip(1 - (S[:, 1] / .72) ** 2, 0, 1))) & (ang < .85)
        k[fente] = .003
        if hasattr(B, "oeil_brillant"):
            k = k * (1 - .7 * pas(.62, .85, ang))[:, None] * (1 + .5 * pas(.5, .1, ang))[:, None]      # bord d'iris sombre, cœur plus vif
        i, j = np.meshgrid(np.arange(nv - 1), np.arange(nu), indexing="ij")
        q = np.stack([i * nu + j, (i + 1) * nu + j, (i + 1) * nu + (j + 1) % nu, i * nu + (j + 1) % nu], -1).reshape(-1, 4)
        f = np.r_[q[:, [0, 1, 2]], q[:, [0, 2, 3]]]
        FF.append(f + sum(len(v) for v in VV)); VV.append(c * [s, 1, 1] + r * P); KK.append(k)
    return np.concatenate(VV), np.concatenate(FF), np.concatenate(KK)


def eclairage():
    w = bpy.data.worlds.new("ciel"); bpy.context.scene.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.50, .56, .64, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .55
    for e, a, c, t in ((3.2, (50, 0, 35), (1, .93, .84), .06), (1.1, (65, 0, 200), (.65, .78, 1), .3)):
        s = bpy.data.lights.new("s", "SUN"); s.energy = e; s.color = c; s.angle = t
        o = bpy.data.objects.new("s", s); o.rotation_euler = np.radians(a); bpy.context.scene.collection.objects.link(o)
    s = objet("sol", np.array([[-60, -60, 0], [60, -60, 0], [60, 60, 0], [-60, 60, 0]], float), np.array([[0, 1, 2], [0, 2, 3]]), lisse=False)
    m = bpy.data.materials.new("sol"); m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.10, .10, .095, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .95
    s.data.materials.append(m)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 24
    sc.cycles.use_denoising = True
    sc.view_settings.view_transform = "AgX"; sc.view_settings.exposure = .35
    sc.render.image_settings.file_format = "JPEG"; sc.render.image_settings.quality = 90


def photo(fichier, az, cible, dist, haut=10, focale=60, dim=(960, 640)):
    from mathutils import Vector
    sc = bpy.context.scene
    cam = sc.camera
    if not cam:
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.lens = focale
    a, h = math.radians(az), math.radians(haut)
    d = Vector((math.sin(a) * math.cos(h), -math.cos(a) * math.cos(h), math.sin(h)))
    cam.location = Vector(cible) + d * dist
    cam.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    sc.render.resolution_x, sc.render.resolution_y = dim
    sc.render.filepath = SORTIE + "/" + fichier
    bpy.ops.render.render(write_still=True)


def planche(noms, sortie, col=2):
    from PIL import Image
    I = [Image.open(SORTIE + "/" + n) for n in noms]
    w, h = I[0].size
    P = Image.new("RGB", (w * col, h * -(-len(I) // col)))
    for k, i in enumerate(I):
        P.paste(i, (k % col * w, k // col * h))
    P.save(SORTIE + "/" + sortie, quality=88)
    for n in noms:
        os.remove(SORTIE + "/" + n)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.threads_mode = "FIXED"; bpy.context.scene.render.threads = int(os.environ.get("FILS", "4"))
if mode == "nue":
    # la forme seule, en terre grise : volumes, pointes et yeux, sans écailles ni couleurs
    W, F = surface(B.volumes, fin)
    pc = Pieces(); B.pieces(pc)
    hv, hf, hm, hh, _ = pc.maille(True)
    ov, of, ok_ = oeil(None)
    m = matiere_fine()
    terre = np.array([.16, .155, .15])
    for n, v, f in (("peau", W, F), ("pieces", hv, hf), ("yeux", ov, of)):
        objet(n, v, f, np.tile(terre, (len(v), 1)), np.full(len(v), .7)).data.materials.append(m)
    eclairage()
    L = []
    for i, v in enumerate(B.vues):
        photo("_%d.jpg" % i, *v); L.append("_%d.jpg" % i); dire("vue", i)
    planche(L, nom + "-nue.jpg")
    sys.exit(0)
# cuisson par morceaux, un Blender à la fois (chaque étape est un processus, son résultat est enregistré dans CACHE) :
#   fabrique.py <bete> preparer <finesse>      peau fine, maillage léger et dépliage
#   fabrique.py <bete> cuire <finesse> <morceau>   pour chaque morceau de finir.MORCEAUX
#   fabrique.py <bete> achever <finesse>       textures réunies, squelette, gestes, GLB
CACHE = os.path.abspath(os.environ.get("CACHE", "sortie/morceaux"))
os.makedirs(CACHE, exist_ok=True)
ETAPE = mode if mode in ("preparer", "cuire", "achever") else "tout"
MORCEAU = sys.argv[4] if mode == "cuire" else ""
if ETAPE in ("cuire", "achever"):
    W = F = K = rug = None
    if ETAPE == "cuire":
        q = np.load(CACHE + "/fine.npz")
        W, F, K, rug = q["W"], q["F"], q["K"], q["rug"]
        del q
    pc = Pieces()
    B.pieces(pc)
    hv, hf, hm, ho, hh = pc.maille(True)
    hk, hr = piece_couleurs(hv, hf, hm, hh)
    ov, of, ok_ = oeil(None)
    import finir
    finir.tout(globals())
    sys.exit(0)
V0, W, F, K, rug, part = peau()
if ETAPE == "preparer":
    np.savez(CACHE + "/fine.npz", W=W.astype("f4"), F=F.astype("i4"), K=K.astype("f4"), rug=rug.astype("f4"))
    del V0, part
pc = Pieces()
B.pieces(pc)
hv, hf, hm, ho, hh = pc.maille(True)
hk, hr = piece_couleurs(hv, hf, hm, hh)
ov, of, ok_ = oeil(None)


def poser_scene():
    m = matiere_fine()
    for n, v, f, k, r in (("peau", W, F, K, rug), ("pieces", hv, hf, hk, hr), ("yeux", ov, of, ok_, np.full(len(ov), getattr(B, "oeil_brillant", .12)))):
        objet(n, v, f, k, r).data.materials.append(m)
    eclairage()


if mode in ("forme", "ebauche", "ebauche+tout"):
    poser_scene()
if mode == "forme":
    L = []
    for i, v in enumerate(B.vues):
        photo("_%d.jpg" % i, *v); L.append("_%d.jpg" % i); dire("vue", i)
    planche(L, nom + "-forme.jpg")
if mode.startswith("ebauche"):
    # pour l'outil d'IA : une image à fond transparent et la sculpture allégée
    sc = bpy.context.scene
    bpy.data.objects["sol"].hide_render = True
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"
    y = (W[:, 1].min() + W[:, 1].max()) / 2
    z = W[:, 2].max() / 2
    for q, az in (("avant", 40), ("profil", 90), ("arriere", 145)):
        photo("%s-detoure-%s.png" % (nom, q), az, (0, y, z), 2.35 * (W[:, 1].max() - W[:, 1].min()), 6, 60, (1024, 1024))
    o = bpy.data.objects["peau"]
    md = o.modifiers.new("d", "DECIMATE"); md.ratio = 90000 / len(F)
    for x in bpy.data.objects:
        x.select_set(x.name in ("peau", "pieces", "yeux"))
    bpy.ops.export_scene.gltf(filepath=SORTIE + "/" + nom + "-ebauche.glb", use_selection=True, export_apply=True, export_vertex_color="ACTIVE")
if mode.endswith("tout") or ETAPE == "preparer":
    for x in list(bpy.data.objects):
        bpy.data.objects.remove(x)
    import finir
    finir.tout(globals())
