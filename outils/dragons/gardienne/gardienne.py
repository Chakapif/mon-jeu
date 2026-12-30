"""Cethiel, vieille gardienne : premier jet sur le prédateur (timsblends, CC-BY 4.0).
   blender-python : gardienne.py -- entree.blend sortie.blend [taille_image]
Peau de pierre cuite dans de nouvelles images (gris, ventre clair, dos sombre, une teinte par écaille,
mousse sur le dessus, peau neuve rosée, cicatrices claires sur la tête), deux cornes dont une cassée,
plaques d'os en rangs sur le dos, yeux ternes dont un voilé. Tous les choix sont provisoires."""
import bpy, bmesh, sys, math, random
import mathutils
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
entree, sortie = argv[0], argv[1]
TAILLE = int(argv[2]) if len(argv) > 2 else 2048
random.seed(7)
bpy.ops.wm.open_mainfile(filepath=entree)
sc = bpy.context.scene
OBJ = {o.name: o for o in bpy.data.objects if o.type == 'MESH'}
OEIL = (Vector((0.44, -6.74, 3.08)) + Vector((-0.44, -6.74, 3.08))) / 2


def noeuds(m):
    return m.node_tree.nodes, m.node_tree.links


# ---------------------------------------------------------------- couleur de pierre
def graphe_couleur(mat):
    """Ajoute au matériau un graphe qui calcule la nouvelle couleur ; rend la prise de sortie."""
    N, Lk = noeuds(mat)
    tex = [n for n in N if n.type == 'TEX_IMAGE']
    base = next(t for t in tex if any(l.to_socket.name == "Base Color" for l in t.outputs[0].links))
    mr = next((t for t in tex if any(l.to_node.type == 'SEPARATE_COLOR' for l in t.outputs[0].links)), None)

    def nd(t, **kw):
        n = N.new(t)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def math_(op, a, b=None, clamp=False):
        n = nd('ShaderNodeMath', operation=op, use_clamp=clamp)
        for i, x in enumerate((a, b)):
            if x is None:
                continue
            if isinstance(x, (int, float)):
                n.inputs[i].default_value = x
            else:
                Lk.new(x, n.inputs[i])
        return n.outputs[0]

    def plage(x, a, b):
        n = nd('ShaderNodeMapRange', clamp=True)
        Lk.new(x, n.inputs["Value"])
        n.inputs["From Min"].default_value, n.inputs["From Max"].default_value = a, b
        return n.outputs[0]

    def melange(f, a, b, mode='MIX'):
        n = nd('ShaderNodeMix', data_type='RGBA', blend_type=mode, clamp_result=True)
        for sock, x in ((n.inputs[0], f), (n.inputs[6], a), (n.inputs[7], b)):
            if isinstance(x, (int, float)):
                sock.default_value = x
            elif isinstance(x, tuple):
                sock.default_value = (*x, 1.0)
            else:
                Lk.new(x, sock)
        return n.outputs[2]

    geo = nd('ShaderNodeNewGeometry')
    pos, nor = geo.outputs["Position"], geo.outputs["Normal"]
    sep_n = nd('ShaderNodeSeparateXYZ'); Lk.new(nor, sep_n.inputs[0])
    sep_p = nd('ShaderNodeSeparateXYZ'); Lk.new(pos, sep_p.inputs[0])
    nz, z = sep_n.outputs["Z"], sep_p.outputs["Z"]

    # gris pierre depuis la luminance d'origine, contraste relevé
    bw = nd('ShaderNodeRGBToBW'); Lk.new(base.outputs[0], bw.inputs[0])
    lum = plage(bw.outputs[0], 0.02, 0.19)
    ramp = nd('ShaderNodeValToRGB'); Lk.new(lum, ramp.inputs[0])
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.0, (0.035, 0.034, 0.032, 1)
    e[1].position, e[1].color = 1.0, (0.42, 0.40, 0.37, 1)
    mid = e.new(0.45); mid.color = (0.15, 0.145, 0.135, 1)
    c = melange(0.10, ramp.outputs[0], base.outputs[0])          # un souvenir de l'olive d'origine

    # une teinte et une clarté par écaille (deux tailles de cellules)
    for echelle, ampl in ((2.6, 0.32), (8.0, 0.18)):
        vo = nd('ShaderNodeTexVoronoi'); vo.inputs["Scale"].default_value = echelle
        Lk.new(pos, vo.inputs["Vector"])
        v = nd('ShaderNodeRGBToBW'); Lk.new(vo.outputs["Color"], v.inputs[0])
        f = math_('MULTIPLY_ADD', v.outputs[0], ampl * 2)
        f.node.inputs[2].default_value = 1.0 - ampl
        c = melange(1.0, c, f, 'MULTIPLY')
        teinte = melange(0.5, (0.95, 0.97, 1.05), (1.06, 1.0, 0.92))
        teinte.node.inputs[0].default_value = 0.5
        Lk.new(vo.outputs["Color"], teinte.node.inputs[0]) if echelle < 3 else None
        c = melange(0.6, c, teinte, 'MULTIPLY')

    # dos sombre, ventre clair (au moins deux fois)
    dessus = math_('MULTIPLY', plage(nz, 0.15, 0.85), plage(z, 1.6, 3.6))
    c = melange(math_('MULTIPLY', dessus, 0.45), c, (0.0, 0.0, 0.0))
    ventre = math_('MULTIPLY', plage(nz, -0.05, -0.65), plage(z, 3.4, 1.4))
    clair = melange(1.0, c, (2.3, 2.25, 2.15), 'MULTIPLY')
    clair = melange(1.0, clair, (0.07, 0.066, 0.06), 'ADD')
    c = melange(ventre, c, clair)

    # peau neuve, plus colorée, là où des écailles sont tombées (flancs seulement)
    tache = nd('ShaderNodeTexNoise'); tache.inputs["Scale"].default_value = 1.7; tache.inputs["Detail"].default_value = 4
    Lk.new(pos, tache.inputs["Vector"])
    f_tache = math_('MULTIPLY', plage(tache.outputs["Fac"], 0.70, 0.76), math_('SUBTRACT', 1.0, dessus, True))
    c = melange(math_('MULTIPLY', f_tache, 0.55), c, (0.34, 0.22, 0.18))

    # cicatrices claires : des traits droits, de griffes, gauche et droite différents
    plat = nd('ShaderNodeVectorMath', operation='MULTIPLY'); Lk.new(pos, plat.inputs[0]); plat.inputs[1].default_value = (0, 1, 1)
    sep_x = sep_p.outputs["X"]

    def segment(a, b, large):
        cote = 1.0 if a[0] > 0 else -1.0
        a, b = Vector((0, a[1], a[2])), Vector((0, b[1], b[2]))
        ab = b - a
        pa = nd('ShaderNodeVectorMath', operation='SUBTRACT'); Lk.new(plat.outputs[0], pa.inputs[0]); pa.inputs[1].default_value = a
        dt = nd('ShaderNodeVectorMath', operation='DOT_PRODUCT'); Lk.new(pa.outputs[0], dt.inputs[0]); dt.inputs[1].default_value = ab
        t = math_('DIVIDE', dt.outputs["Value"], ab.length_squared, True)
        sca = nd('ShaderNodeVectorMath', operation='SCALE'); sca.inputs[0].default_value = ab; Lk.new(t, sca.inputs["Scale"])
        d = nd('ShaderNodeVectorMath', operation='SUBTRACT'); Lk.new(pa.outputs[0], d.inputs[0]); Lk.new(sca.outputs[0], d.inputs[1])
        ln = nd('ShaderNodeVectorMath', operation='LENGTH'); Lk.new(d.outputs[0], ln.inputs[0])
        # plus large au milieu, effilée aux bouts, bord rongé
        milieu = math_('MULTIPLY', math_('SINE', math_('MULTIPLY', t, math.pi)), large)
        bruit = nd('ShaderNodeTexNoise'); bruit.inputs["Scale"].default_value = 30; Lk.new(pos, bruit.inputs["Vector"])
        bord = math_('MULTIPLY_ADD', bruit.outputs["Fac"], 0.8); bord.node.inputs[2].default_value = 0.6
        dedans = math_('LESS_THAN', ln.outputs["Value"], math_('MULTIPLY', milieu, bord))
        return math_('MULTIPLY', dedans, math_('GREATER_THAN', math_('MULTIPLY', sep_x, cote), 0.3))
    cicatrices = [
        ((0.26, -7.00, 3.60), (0.66, -6.45, 2.55), 0.045),   # celle qui a voilé l'œil
        ((0.42, -7.20, 3.40), (0.80, -6.70, 2.45), 0.035),
        ((0.12, -7.30, 3.10), (0.50, -6.95, 2.20), 0.03),
        ((-0.55, -7.35, 2.35), (-0.95, -6.20, 2.85), 0.03),  # joue gauche, une seule
        ((-1.10, -4.70, 4.10), (-1.65, -3.10, 2.90), 0.06),  # épaule gauche
        ((-0.95, -4.50, 4.30), (-1.45, -2.90, 3.20), 0.05),
        ((1.30, -1.00, 4.20), (1.55, 0.90, 3.10), 0.05),     # flanc droit
    ]
    marque = None
    for a, b, l in cicatrices:
        m = segment(a, b, l)
        marque = m if marque is None else math_('MAXIMUM', marque, m)
    c = melange(math_("MULTIPLY", marque, 0.75), c, (0.25, 0.225, 0.20))

    # creux : l'occlusion d'origine, appuyée
    if mr is not None:
        sep = nd('ShaderNodeSeparateColor'); Lk.new(mr.outputs[0], sep.inputs[0])
        ao = math_('POWER', sep.outputs[0], 2.2)
        c = melange(1.0, c, ao, 'MULTIPLY')

    # mousse : seulement sur le dessus (dos, nuque), par plaques
    mo = nd('ShaderNodeTexNoise'); mo.inputs["Scale"].default_value = 0.8; mo.inputs["Detail"].default_value = 8
    mo.inputs["Roughness"].default_value = 0.65
    Lk.new(pos, mo.inputs["Vector"])
    fin = nd('ShaderNodeTexNoise'); fin.inputs["Scale"].default_value = 14; Lk.new(pos, fin.inputs["Vector"])
    couv = math_('MULTIPLY', math_('MULTIPLY', plage(nz, 0.5, 0.85), plage(z, 2.9, 4.4)), plage(mo.outputs["Fac"], 0.47, 0.6))
    mousse = melange(fin.outputs["Fac"], (0.045, 0.06, 0.018), (0.13, 0.16, 0.05))
    c = melange(math_('MULTIPLY', couv, 0.92), c, mousse)
    return c, base


def cuire(o):
    mat = o.material_slots[0].material
    c, base = graphe_couleur(mat)
    N, Lk = noeuds(mat)
    out = next(n for n in N if n.type == 'OUTPUT_MATERIAL')
    ancien = out.inputs["Surface"].links[0].from_socket
    em = N.new('ShaderNodeEmission'); Lk.new(c, em.inputs[0])
    Lk.new(em.outputs[0], out.inputs["Surface"])
    img = bpy.data.images.new(f"gardienne_{o.name}", TAILLE, TAILLE)
    cible = N.new('ShaderNodeTexImage'); cible.image = img
    for n in N:
        n.select = False
    cible.select = True; N.active = cible
    for x in bpy.data.objects:
        x.select_set(False)
    o.select_set(True); bpy.context.view_layer.objects.active = o
    sc.render.engine = 'CYCLES'; sc.cycles.samples = 4; sc.cycles.device = 'CPU'
    sc.render.bake.margin = 12
    bpy.ops.object.bake(type='EMIT')
    img.filepath_raw = str(__import__("pathlib").Path(sortie).with_name(img.name + ".png")); img.file_format = 'PNG'; img.save()
    # matériau final : couleur cuite, relief d'origine, mat
    Lk.new(ancien, out.inputs["Surface"])
    p = next(n for n in N if n.type == 'BSDF_PRINCIPLED')
    Lk.new(cible.outputs[0], p.inputs["Base Color"])
    for l in list(p.inputs["Roughness"].links):
        Lk.remove(l)
    p.inputs["Roughness"].default_value = 0.86
    p.inputs["Metallic"].default_value = 0.0
    if "Specular IOR Level" in p.inputs:
        p.inputs["Specular IOR Level"].default_value = 0.35
    for n in [em]:
        N.remove(n)


for nom in ("membres", "corps", "tete"):
    cuire(OBJ[nom])
    print("cuit", nom)

# ---------------------------------------------------------------- yeux ternes, un voilé
for nom, couleur, rug in (("oeil_g", (0.42, 0.42, 0.40), 0.55), ("oeil_d", (0.10, 0.055, 0.02), 0.25)):
    m = bpy.data.materials.new(f"m_{nom}"); m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*couleur, 1); p.inputs["Roughness"].default_value = rug
    o = OBJ[nom]; o.data.materials.clear(); o.data.materials.append(m)
    o.scale = (0.8, 0.8, 0.7)                                   # plus petit, mi-clos
    c = sum((v.co for v in o.data.vertices), Vector()) / len(o.data.vertices)
    o.data.transform(Matrix.Translation(-c)); o.location = c + Vector((0, 0.03, -0.02))

# ---------------------------------------------------------------- outils de surface
dg = bpy.context.evaluated_depsgraph_get()


def toucher(x, y, haut=20.0):
    """Point de la peau sous (x, y), vu d'en haut, et sa normale."""
    ok, p, n, *_ = sc.ray_cast(dg, Vector((x, y, haut)), Vector((0, 0, -1)))
    return (p, n) if ok else (None, None)


def os_mat(nom, r, g, b, rug=0.75):
    m = bpy.data.materials.new(nom); m.use_nodes = True
    N, Lk = noeuds(m)
    p = N["Principled BSDF"]
    geo = N.new('ShaderNodeNewGeometry'); sep = N.new('ShaderNodeSeparateXYZ'); Lk.new(geo.outputs["Normal"], sep.inputs[0])
    no = N.new('ShaderNodeTexNoise'); no.inputs["Scale"].default_value = 6; no.inputs["Detail"].default_value = 6
    Lk.new(geo.outputs["Position"], no.inputs["Vector"])
    ra = N.new('ShaderNodeValToRGB'); Lk.new(no.outputs["Fac"], ra.inputs[0])
    ra.color_ramp.elements[0].color = (r * 0.55, g * 0.55, b * 0.55, 1); ra.color_ramp.elements[1].color = (r, g, b, 1)
    mo = N.new('ShaderNodeMapRange'); Lk.new(sep.outputs["Z"], mo.inputs[0])
    mo.inputs["From Min"].default_value, mo.inputs["From Max"].default_value = 0.55, 0.9
    mn = N.new('ShaderNodeTexNoise'); mn.inputs["Scale"].default_value = 3; Lk.new(geo.outputs["Position"], mn.inputs["Vector"])
    mm = N.new('ShaderNodeMath'); mm.operation = 'MULTIPLY'; Lk.new(mo.outputs[0], mm.inputs[0])
    mr = N.new('ShaderNodeMapRange'); Lk.new(mn.outputs["Fac"], mr.inputs[0]); mr.inputs["From Min"].default_value = 0.45; mr.inputs["From Max"].default_value = 0.58
    Lk.new(mr.outputs[0], mm.inputs[1])
    mix = N.new('ShaderNodeMix'); mix.data_type = 'RGBA'
    Lk.new(mm.outputs[0], mix.inputs[0]); Lk.new(ra.outputs[0], mix.inputs[6]); mix.inputs[7].default_value = (0.07, 0.09, 0.03, 1)
    Lk.new(mix.outputs[2], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = rug
    return m


M_OS = os_mat("plaques", 0.13, 0.125, 0.115, 0.85)
M_CORNE = os_mat("corne", 0.26, 0.24, 0.20, 0.6)


def corne(base, direction, longueur, rayon, cassee, nom, bas=Vector((0, 1.0, -0.15))):
    """Corne courbée vers l'arrière ; cassée : coupée net, bord ébréché."""
    bm = bmesh.new()
    seg, tour = 18, 14
    arret = 0.48 if cassee else 1.0
    d = direction.normalized()
    anneaux = []
    for i in range(seg + 1):
        t = i / seg * arret
        # la courbe : l'axe s'incline peu à peu vers l'arrière et le bas
        axe = (d + bas * 0.9 * t * t).normalized()
        centre = base + (d * t + bas * 0.45 * t * t * t) * longueur
        r = rayon * (1 - t) ** 0.9 + 0.01
        u = axe.orthogonal().normalized(); w = axe.cross(u)
        anneau = []
        for j in range(tour):
            a = 2 * math.pi * j / tour
            rr = r * (1 + 0.06 * math.sin(7 * a + i))         # cannelures
            if cassee and i == seg:
                rr *= 0.92
            p = centre + (u * math.cos(a) + w * math.sin(a)) * rr
            if cassee and i == seg:
                p += axe * longueur * random.uniform(-0.05, 0.04)
            anneau.append(bm.verts.new(p))
        anneaux.append(anneau)
    for i in range(seg):
        for j in range(tour):
            a, b = anneaux[i][j], anneaux[i][(j + 1) % tour]
            c, e = anneaux[i + 1][(j + 1) % tour], anneaux[i + 1][j]
            bm.faces.new((a, b, c, e))
    bout = bm.faces.new(anneaux[-1])
    if cassee:
        # cassure : le centre creusé et irrégulier
        r = bmesh.ops.poke(bm, faces=[bout])
        for v in r["verts"]:
            v.co -= (d + bas * 0.9 * arret * arret).normalized() * longueur * 0.04
    me = bpy.data.meshes.new(nom); bm.to_mesh(me); bm.free()
    for p in me.polygons:
        p.use_smooth = True
    o = bpy.data.objects.new(nom, me); sc.collection.objects.link(o)
    me.materials.append(M_CORNE)
    return o


# place des cornes : l'arrière du crâne, au-dessus et derrière les yeux
for cote, cassee in ((1, True), (-1, False)):
    meilleur = None
    for k in range(-6, 7):
        for l in range(0, 12):
            x, y = cote * (0.62 + 0.03 * k), -6.75 + 0.06 * l
            p, n = toucher(x, y)
            if p is not None and (meilleur is None or p.z > meilleur[0].z):
                meilleur = (p, n)
    p, n = meilleur
    print("corne", cote, p, n)
    corne(p - n * 0.06, Vector((cote * 0.55, -0.3, 0.8)), 1.6, 0.23, cassee, f"corne_{'cassee' if cassee else 'entiere'}")

# ---------------------------------------------------------------- plaques d'os en rangs sur le dos
plaques = []
y = -5.6
while y < 5.2:
    for rang, (dx, taille) in enumerate(((0.0, 1.0), (0.42, 0.72), (-0.42, 0.72), (0.8, 0.5), (-0.8, 0.5))):
        yy = y + (0.2 if rang in (1, 2) else 0) + random.uniform(-0.05, 0.05)
        crete, _ = toucher(0, yy)
        if crete is None:
            continue
        p, n = toucher(dx * (1.0 if yy < 1.5 else 0.6), yy)
        if p is None or p.z < crete.z - 1.2 or n.z < 0.35:
            continue
        f = taille * (1.15 if -4.5 < yy < 0.5 else 0.8 if yy < 3 else 0.55) * random.uniform(0.85, 1.15)
        if rang >= 3 and random.random() < 0.35:
            continue                                             # rangs extérieurs incomplets
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1)
        o = bpy.context.object
        for v in o.data.vertices:
            v.co += Vector([random.uniform(-0.12, 0.12) for _ in range(3)])
            if v.co.z < 0:
                v.co.z *= 0.3
            else:
                v.co.z += 0.45 * max(0.0, 1 - abs(v.co.x) * 2.2)   # une arête
        o.scale = (0.30 * f, 0.46 * f, 0.13 * f)
        o.rotation_mode = 'QUATERNION'
        o.rotation_quaternion = n.to_track_quat('Z', 'Y') @ mathutils.Quaternion((1, 0, 0), math.radians(-18))
        o.location = p - n * 0.04 * f
        o.data.materials.append(M_OS)
        for poly in o.data.polygons:
            poly.use_smooth = True
        plaques.append(o)
    y += 0.55
print("plaques", len(plaques))
for x in bpy.data.objects:
    x.select_set(x in plaques)
bpy.context.view_layer.objects.active = plaques[0]
bpy.ops.object.join()
bpy.context.object.name = "plaques"
bpy.ops.wm.save_as_mainfile(filepath=sortie)
print("ecrit", sortie)
