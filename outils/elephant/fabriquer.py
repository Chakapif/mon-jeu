"""Fabrique assets/creatures/elephant_guerre/elephant_guerre.glb.

Départ : « Elephant », Poly by Google, CC-BY 3.0, https://poly.pizza/m/a27MA0rXyyj
(banque/polypizza/creatures). Le maillage est arrondi, repeint, armé, reçoit une
nacelle et un squelette ; les gestes sont dans gestes.py. Avec Blender en module
Python (bpy 5), dans un dossier vide, où restent aussi les deux images :

    python3 outils/elephant/fabriquer.py <dossier>/elephant_guerre.glb

TAILLE (2048) et ECH (8) : côté de la texture et finesse du calcul. Environ 5 min.
"""
import bpy, bmesh, sys, math, os
from mathutils import Vector, Matrix, Euler, noise
from mathutils.bvhtree import BVHTree
ICI = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.path.join(ICI, '../../banque/polypizza/creatures/elephant_a27MA0rXyyj.glb')
SORTIE = os.path.abspath(sys.argv[-1])
# Tout est dessiné pour un dos à 4 m du sol, puis agrandi de K.
K = 1.2
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SOURCE)
sc = bpy.context.scene
o = next(x for x in bpy.data.objects if x.type == 'MESH')
o.name = 'Elephant'
for v in o.data.vertices:
    v.co *= 4.0 / 8.291

def actif(*L):
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for x in L:
        x.select_set(True)
    bpy.context.view_layer.objects.active = L[0]
actif(o)
bm = bmesh.new()
bm.from_mesh(o.data)
defv = bm.verts.layers.int.new('defense')
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.002)

# Les défenses sont des morceaux à part, petits : agrandies, comme un vieux mâle.
def ile(v0):
    vu = {v0}
    p = [v0]
    while p:
        for e in p.pop().link_edges:
            for b in e.verts:
                if b not in vu:
                    vu.add(b)
                    p.append(b)
    return vu
fait = set()
DEF = []
for v in list(bm.verts):
    if v in fait:
        continue
    I = ile(v)
    fait |= I
    if len(I) < 60:
        DEF.append(I)
for I in DEF:
    s = 1 if next(iter(I)).co.x > 0 else -1
    base = Vector((s * 0.33, -1.95, 2.22))
    for v in I:
        d = v.co - base
        t = max(0, -d.y)
        v.co = base + Vector((d.x * 1.7 + s * 0.1 * t, d.y * 1.55, d.z * 1.7 + 0.16 * t * t))
        v[defv] = 1
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bmesh.ops.join_triangles(bm, faces=bm.faces, angle_face_threshold=math.radians(35), angle_shape_threshold=math.radians(45))
bm.to_mesh(o.data)
bm.free()
m = o.modifiers.new('s', 'SUBSURF')
m.levels = 1
m.subdivision_type = 'CATMULL_CLARK'
bpy.ops.object.modifier_apply(modifier='s')
for p in o.data.polygons:
    p.use_smooth = True
arbre = BVHTree.FromPolygons([v.co for v in o.data.vertices], [p.vertices for p in o.data.polygons])
# --- Pièces ajoutées : chacune a une matière et un os.
PIECES = []

def piece(nom, V, F, mat, os_, lisse=False):
    me = bpy.data.meshes.new(nom)
    me.from_pydata([tuple(v) for v in V], [], F)
    ob = bpy.data.objects.new(nom, me)
    sc.collection.objects.link(ob)
    b = bmesh.new()
    b.from_mesh(me)
    bmesh.ops.recalc_face_normals(b, faces=b.faces)
    b.to_mesh(me)
    b.free()
    for p in me.polygons:
        p.use_smooth = lisse
    ob['mat'] = mat
    ob['os'] = os_
    PIECES.append(ob)
    return ob

def pave(nom, c, t, mat, os_, rot=(0, 0, 0), bis=0.02):
    b = bmesh.new()
    bmesh.ops.create_cube(b, size=1.0)
    R = Euler(rot).to_matrix()
    for v in b.verts:
        v.co = Vector((v.co.x * t[0], v.co.y * t[1], v.co.z * t[2]))
    if bis:
        bmesh.ops.bevel(b, geom=b.edges[:], offset=min(bis, min(t) * 0.3), segments=1, affect='EDGES')
    V = [R @ v.co + Vector(c) for v in b.verts]
    b.verts.index_update()
    F = [[v.index for v in f.verts] for f in b.faces]
    b.free()
    return piece(nom, V, F, mat, os_)

def tour(nom, profil, c, axe, mat, os_, n=16, lisse=True):
    """solide de revolution : profil [(rayon, hauteur)] autour de axe."""
    q = Vector((0, 0, 1)).rotation_difference(Vector(axe))
    V = []
    F = []
    for r, h in profil:
        for i in range(n):
            a = i * 2 * math.pi / n
            V.append(q @ Vector((r * math.cos(a), r * math.sin(a), h)) + Vector(c))
    for j in range(len(profil) - 1):
        for i in range(n):
            F.append([j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i])
    F.append(list(range(n))[::-1])
    F.append([(len(profil) - 1) * n + i for i in range(n)])
    return piece(nom, V, F, mat, os_, lisse)

def touche(p, d):
    h = arbre.ray_cast(Vector(p), Vector(d).normalized())
    return (h[0], h[1])

# Couverture : posée sur le dos, puis tombante.
def drap(nom, y0, y1, bas, ny, nt, ecart, mat, dents=0):
    V = []
    F = []
    tm = math.radians(78)
    for j in range(ny + 1):
        y = y0 + (y1 - y0) * j / ny
        ligne = []
        for i in range(-nt, nt + 1):
            t = abs(i) / nt
            s = 1 if i >= 0 else -1
            ang = min(t / 0.62, 1) * tm
            d = Vector((s * math.sin(ang), 0, math.cos(ang)))
            h, _ = touche(Vector((0, y, 2.75)) + d * 4, -d)
            p = (h or Vector((0, y, 3.9))) + d * ecart
            if t > 0.62:
                f = (t - 0.62) / 0.38
                zb = bas + (0.13 * (1 - abs(j / ny * dents % 1 * 2 - 1)) if dents else 0)
                hb, _ = touche(Vector((s * 4, y, max(p.z + (zb - p.z) * f, 2.35))), (-s, 0, 0))
                xb = max(abs(p.x), abs(hb.x) + ecart if hb and abs(hb.x) < 1.35 else 0)
                p = Vector((s * (xb + 0.03 * f * math.sin(y * 11 + s)), y + 0.02 * f * math.sin(y * 7), p.z + (zb - p.z) * f))
            ligne.append(p)
        V += ligne
    L = 2 * nt + 1
    for j in range(ny):
        for i in range(L - 1):
            F.append([j * L + i, j * L + i + 1, (j + 1) * L + i + 1, (j + 1) * L + i])
    return piece(nom, V, F, mat, 'Corps', True)
drap('Couverture', -0.62, 1.72, 1.72, 26, 13, 0.045, 'tissu', dents=6)

def sangle(y, l=0.13):
    V = []
    F = []
    n = 28
    for dy in (-l / 2, l / 2):
        for i in range(n):
            a = i * 2 * math.pi / n
            d = Vector((math.sin(a), 0, math.cos(a)))
            h, _ = touche(Vector((0, y + dy, 2.8)) + d * 4, -d)
            h = h or Vector((0, y + dy, 2.8)) + d
            V.append(h + d * (0.075 if abs(a - math.pi) < 2 else 0.1))
    for i in range(n):
        F.append([i, (i + 1) % n, n + (i + 1) % n, n + i])
    piece('Sangle', V, F, 'cuir', 'Corps', True)
sangle(-0.18)
sangle(1.05)
# Plaque de front : suit le crâne.
V = []
F = []
nz = 12
nx = 8
for j in range(nz + 1):
    t = j / nz
    z = 2.42 + 1.28 * t
    l = 0.13 + 0.34 * math.sin(min(t * 1.25, 1) * math.pi / 2) - 0.16 * max(0, (t - 0.8) / 0.2) ** 2
    for i in range(nx + 1):
        x = (i / nx * 2 - 1) * l
        h, n = touche((x, -4, z), (0, 1, 0))
        h = h or Vector((x, -2.2, z))
        V.append(h + (n or Vector((0, -1, 0))) * 0.05)
for j in range(nz):
    for i in range(nx):
        a = j * (nx + 1) + i
        F.append([a, a + 1, a + nx + 2, a + nx + 1])
f = piece('Front', V, F, 'fer', 'Tete', True)
actif(f)
mo = f.modifiers.new('e', 'SOLIDIFY')
mo.thickness = 0.035
mo.offset = -1
bpy.ops.object.modifier_apply(modifier='e')
h, n = touche((0, -4, 3.22), (0, 1, 0))
tour('Bosse', [(0.15, 0), (0.13, 0.05), (0.05, 0.1), (0.035, 0.26), (0.004, 0.36)], h + n * 0.05, n, 'or', 'Tete')
# Bagues des défenses.
DV = o.data.attributes['defense'].data
for s in (1, -1):
    P = [v.co for v in o.data.vertices if DV[v.index].value > 0 and v.co.x * s > 0]
    y0, y1 = (max((p.y for p in P)), min((p.y for p in P)))

    def coupe(t):
        y = y0 + (y1 - y0) * t
        Q = sorted(P, key=lambda p: abs(p.y - y))[:10]
        c = sum(Q, Vector()) / len(Q)
        return (c, max(((p - c).length for p in Q if abs(p.y - c.y) < 0.12)) if any((abs(p.y - c.y) < 0.12 for p in Q)) else 0.06)
    for t in (0.45, 0.7):
        c, r = coupe(t)
        d = (coupe(min(t + 0.15, 1))[0] - coupe(t - 0.15)[0]).normalized()
        r = min(max(r * 0.95, 0.04), 0.085)
        tour('Bague', [(r, -0.045), (r * 1.25, -0.035), (r * 1.25, 0.035), (r, 0.045)], c, d, 'or', 'Tete', 12)
Z = 4.06
for s in (1, -1):
    pave('Longeron', (s * 0.62, 0.5, Z - 0.1), (0.16, 2.35, 0.16), 'bois', 'Nacelle')
for y in (-0.4, 0.5, 1.4):
    pave('Traverse', (0, y, Z - 0.03), (1.75, 0.14, 0.12), 'bois', 'Nacelle')
for i in range(7):
    pave('Plancher', (-0.72 + i * 0.24, 0.5, Z + 0.05), (0.225, 2.3, 0.05), 'bois', 'Nacelle', bis=0.008)
for x in (0.84, -0.84):
    for y in (-0.62, 0.5, 1.62):
        pave('Montant', (x, y, Z + 0.42), (0.11, 0.11, 0.86), 'bois', 'Nacelle')
    for k in range(3):
        pave('Planche', (x * 1.02, 0.5, Z + 0.2 + k * 0.235), (0.05, 2.3, 0.2), 'bois', 'Nacelle', rot=(0, 0, 0.0), bis=0.01)
    pave('Lisse', (x, 0.5, Z + 0.86), (0.14, 2.42, 0.07), 'cuir', 'Nacelle')
    for y in (-0.06, 1.06):
        tour('Bouclier', [(0.36, 0), (0.37, 0.03), (0.31, 0.05), (0.13, 0.075), (0.11, 0.12), (0.03, 0.15)], (x * 1.07, y, Z + 0.42), (x, 0, 0), 'bouclier', 'Nacelle', 18)
for y in (-0.62, 1.62):
    for k in range(3 if y > 0 else 2):
        pave('Planche', (0, y + (0.02 if y > 0 else -0.02), Z + 0.2 + k * 0.235), (1.65, 0.05, 0.2), 'bois', 'Nacelle', bis=0.01)
    pave('Lisse', (0, y, Z + (0.86 if y > 0 else 0.64)), (1.8, 0.13, 0.07), 'cuir', 'Nacelle')
for s in (1, -1):
    tour('Hampe', [(0.03, 0), (0.025, 1.9), (0.05, 1.92), (0.004, 2.12)], (s * 0.84, 1.62, Z + 0.8), (0, 0, 1), 'bois', 'Nacelle', 8)
    V = []
    F = []
    for j in range(9):
        for i in range(5):
            V.append((s * (0.84 + 0.0) + 0.05 * math.sin(j * 0.7 + s), 1.64 + j * 0.085, Z + 2.62 - i * 0.16 * (1 - 0.085 * j) - 0.018 * j))
    for j in range(8):
        for i in range(4):
            a = j * 5 + i
            F.append([a, a + 1, a + 6, a + 5])
    piece('Banniere', V, F, 'tissu', 'Nacelle', True)
for s in (1, -1):
    h, n = touche((s * 4, -1.86, 2.94), (-s, 0, 0))
    bb = bmesh.new()
    bmesh.ops.create_uvsphere(bb, u_segments=10, v_segments=8, radius=0.065)
    bb.verts.index_update()
    piece('Oeil', [v.co + h - n * 0.012 for v in bb.verts], [[v.index for v in f.verts] for f in bb.faces], 'oeil', 'Tete', True)
    bb.free()

# --- Matières calculées, cuites ensuite dans une seule image.
def lin(h):
    return tuple(((int(h[i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)))

def matiere(nom):
    m = bpy.data.materials.new(nom)
    m.use_nodes = True
    N = m.node_tree.nodes
    L = m.node_tree.links
    N.clear()
    out = N.new('ShaderNodeOutputMaterial')
    em = N.new('ShaderNodeEmission')
    bs = N.new('ShaderNodeBsdfPrincipled')
    g = N.new('ShaderNodeNewGeometry')

    def n(t, **k):
        x = N.new(t)
        for a, b in k.items():
            if a.startswith('_'):
                setattr(x, a[1:], b)
            else:
                x.inputs[a.replace('__', ' ')].default_value = b
        return x

    def bruit(ech, det=4, ru=0.6, vec=None):
        x = n('ShaderNodeTexNoise', Scale=ech, Detail=det, Roughness=ru)
        L.new(vec or g.outputs['Position'], x.inputs['Vector'])
        return x.outputs[0]

    def rampe(e, *pts):
        r = N.new('ShaderNodeValToRGB')
        c = r.color_ramp
        while len(c.elements) < len(pts):
            c.elements.new(0.5)
        for el, (p, h) in zip(c.elements, pts):
            el.position = p
            el.color = (*lin(h), 1) if isinstance(h, str) else (h, h, h, 1)
        L.new(e, r.inputs[0])
        return r.outputs[0]

    def mel(a, b, f, mode='MIX'):
        x = N.new('ShaderNodeMix')
        x.data_type = 'RGBA'
        x.blend_type = mode
        x.clamp_factor = True
        for s, v in ((6, a), (7, b)):
            if hasattr(v, 'links') or hasattr(v, 'is_output'):
                L.new(v, x.inputs[s])
            else:
                x.inputs[s].default_value = (*lin(v), 1)
        if hasattr(f, 'is_output'):
            L.new(f, x.inputs[0])
        else:
            x.inputs[0].default_value = f
        return x.outputs[2]

    def math_(op, a, b=0.0, c=False):
        x = N.new('ShaderNodeMath')
        x.operation = op
        x.use_clamp = c
        for i, v in enumerate((a, b)):
            if hasattr(v, 'is_output'):
                L.new(v, x.inputs[i])
            else:
                x.inputs[i].default_value = v
        return x.outputs[0]
    sep = N.new('ShaderNodeSeparateXYZ')
    L.new(g.outputs['Position'], sep.inputs[0])
    X, Y, Zz = sep.outputs
    ao = n('ShaderNodeAmbientOcclusion', Distance=0.7)
    ao.samples = 16

    def etire(sx, sy, sz):
        x = N.new('ShaderNodeVectorMath')
        x.operation = 'MULTIPLY'
        L.new(g.outputs['Position'], x.inputs[0])
        x.inputs[1].default_value = (sx, sy, sz)
        return x.outputs[0]

    def voro(ech, vec=None):
        x = n('ShaderNodeTexVoronoi', Scale=ech)
        x.feature = 'DISTANCE_TO_EDGE'
        L.new(vec or g.outputs['Position'], x.inputs['Vector'])
        return x.outputs[0]
    return dict(m=m, N=N, L=L, n=n, bruit=bruit, rampe=rampe, mel=mel, math=math_, X=X, Y=Y, Z=Zz, ao=ao, etire=etire, voro=voro, em=em, bs=bs, out=out, g=g)
MATS = {}

def finir(nom, k, couleur, relief, force, dist):
    L = k['L']
    c = k['mel'](couleur, k['rampe'](k['ao'].outputs[1], (0.15, 0.22), (0.85, 1.0)), 1.0, 'MULTIPLY')
    L.new(c, k['em'].inputs[0])
    b = k['n']('ShaderNodeBump', Strength=force, Distance=dist)
    L.new(relief, b.inputs['Height'])
    L.new(b.outputs[0], k['bs'].inputs['Normal'])
    MATS[nom] = k
k = matiere('peau')
tord = k['n']('ShaderNodeVectorMath')
tord.operation = 'ADD'
nz_ = k['n']('ShaderNodeTexNoise', Scale=2.2, Detail=3.0)
k['L'].new(k['g'].outputs['Position'], nz_.inputs['Vector'])
ec = k['n']('ShaderNodeVectorMath')
ec.operation = 'SCALE'
ec.inputs['Scale'].default_value = 0.35
k['L'].new(nz_.outputs[1], ec.inputs[0])
k['L'].new(k['etire'](0.75, 0.75, 1.7), tord.inputs[0])
k['L'].new(ec.outputs[0], tord.inputs[1])
gros = k['voro'](4.2, tord.outputs[0])
fin = k['voro'](15, tord.outputs[0])
rides = k['math']('MULTIPLY', k['rampe'](gros, (0, 0.25), (0.035, 0.8), (0.12, 1.0)), k['rampe'](fin, (0, 0.3), (0.07, 0.85), (0.2, 1.0)))
base = k['mel'](k['rampe'](k['bruit'](1.3, 5), (0.32, '5d544d'), (0.5, '7b7067'), (0.68, '94887c')), k['rampe'](k['bruit'](9, 4), (0.35, '6a6058'), (0.65, '8d8176')), 0.45)
base = k['mel'](base, k['rampe'](rides, (0, '4a423c'), (1, 'ffffff')), 0.55, 'MULTIPLY')
base = k['mel'](base, '8f7252', k['math']('MULTIPLY', k['rampe'](k['Z'], (0.0, 0.85), (0.75, 0.0)), k['rampe'](k['bruit'](3, 4), (0.35, 0.3), (0.65, 1.0))))
finir('peau', k, base, k['math']('ADD', rides, k['math']('MULTIPLY', k['bruit'](30, 3), 0.25)), 0.9, 0.022)
k = matiere('ivoire')
finir('ivoire', k, k['mel'](k['rampe'](k['bruit'](5, 4, 0.6, k['etire'](1, 0.35, 1)), (0.3, 'b59f78'), (0.7, 'e2d6b8')), '6b5334', k['rampe'](k['Y'], (0, 0.0), (1, 0.0))), k['bruit'](14, 3), 0.25, 0.01)
k = matiere('tissu')
trame = k['bruit'](60, 2)
ty = k['math']('PINGPONG', k['math']('ADD', k['Y'], 0.62), 1.17)
c = k['mel'](k['rampe'](k['bruit'](4, 5), (0.3, '571512'), (0.7, '8a2620')), '3a0f0e', k['rampe'](k['bruit'](1.4, 3), (0.45, 0.0), (0.7, 0.6)))
b1 = k['rampe'](ty, (0.05, 1.0), (0.056, 0.0))
b2 = k['math']('MULTIPLY', k['rampe'](ty, (0.1, 0.0), (0.105, 1.0)), k['rampe'](ty, (0.13, 1.0), (0.135, 0.0)))
bz = k['math']('MULTIPLY', k['rampe'](k['math']('SUBTRACT', k['Z'], 1.6), (0.42, 1.0), (0.425, 0.0)), k['rampe'](k['math']('SUBTRACT', k['Z'], 1.6), (0.36, 0.0), (0.365, 1.0)))
c = k['mel'](c, 'a98238', k['math']('MULTIPLY', k['math']('MAXIMUM', k['math']('MAXIMUM', b1, b2), bz), k['rampe'](k['bruit'](11, 4), (0.3, 0.55), (0.6, 1.0))))
finir('tissu', k, c, trame, 0.35, 0.008)
k = matiere('fer')
finir('fer', k, k['mel'](k['rampe'](k['bruit'](7, 6, 0.7), (0.3, '2c2c2e'), (0.55, '4c4b4b'), (0.75, '74716c')), '5a3a24', k['rampe'](k['bruit'](4, 6, 0.75), (0.55, 0.0), (0.72, 0.8))), k['bruit'](18, 5), 0.45, 0.012)
k = matiere('or')
finir('or', k, k['rampe'](k['bruit'](9, 5), (0.3, '5b4018'), (0.6, 'a27a34'), (0.8, 'c9a256')), k['bruit'](20, 3), 0.3, 0.01)
k = matiere('cuir')
finir('cuir', k, k['rampe'](k['bruit'](8, 5), (0.3, '2c1c12'), (0.7, '5a3c26')), k['bruit'](30, 4), 0.5, 0.01)
k = matiere('bois')
fil = k['bruit'](5, 5, 0.65, k['etire'](7, 0.9, 7))
finir('bois', k, k['rampe'](fil, (0.3, '38271a'), (0.5, '654a31'), (0.72, '8a6a48')), fil, 0.7, 0.012)
k = matiere('bouclier')
finir('bouclier', k, k['mel']('6d1c18', '8a7458', k['rampe'](k['bruit'](7, 6, 0.75), (0.56, 0.0), (0.66, 0.9))), k['bruit'](16, 5), 0.5, 0.012)
k = matiere('oeil')
finir('oeil', k, k['mel']('120c08', '2a1a0e', k['bruit'](20)), k['bruit'](1), 0, 0.001)
# --- Squelette : tous les os pointent vers le haut, donc X est le tangage partout.
OS = {'Racine': ((0, 0, 0), None), 'Corps': ((0, 1.2, 2.9), 'Racine'), 'Nacelle': ((0, 0.5, 3.95), 'Corps'), 'Tete': ((0, -1.3, 3.15), 'Corps'), 'Trompe1': ((0, -2.25, 2.35), 'Tete'), 'Trompe2': ((0, -2.33, 1.8), 'Trompe1'), 'Trompe3': ((0, -2.38, 1.25), 'Trompe2'), 'Trompe4': ((0, -2.4, 0.7), 'Trompe3'), 'OreilleG': ((0.5, -1.45, 3.3), 'Tete'), 'OreilleD': ((-0.5, -1.45, 3.3), 'Tete'), 'Queue1': ((0, 2.5, 3.0), 'Corps'), 'Queue2': ((0, 2.62, 2.05), 'Queue1')}
for c, s in (('G', 1), ('D', -1)):
    OS['AvHaut' + c] = ((s * 0.65, -0.85, 2.3), 'Corps')
    OS['AvBas' + c] = ((s * 0.65, -0.85, 1.15), 'AvHaut' + c)
    OS['AvPied' + c] = ((s * 0.65, -0.85, 0.35), 'AvBas' + c)
    OS['ArHaut' + c] = ((s * 0.65, 1.75, 2.3), 'Corps')
    OS['ArBas' + c] = ((s * 0.65, 1.65, 1.2), 'ArHaut' + c)
    OS['ArPied' + c] = ((s * 0.65, 1.85, 0.35), 'ArBas' + c)
arm = bpy.data.objects.new('Squelette', bpy.data.armatures.new('Squelette'))
sc.collection.objects.link(arm)
actif(arm)
bpy.ops.object.mode_set(mode='EDIT')
for n, (p, _) in OS.items():
    e = arm.data.edit_bones.new(n)
    e.head = Vector(p) * K
    e.tail = e.head + Vector((0, 0, 0.25))
    e.roll = 0
for n, (_, p) in OS.items():
    if p:
        arm.data.edit_bones[n].parent = arm.data.edit_bones[p]
bpy.ops.object.mode_set(mode='OBJECT')

def lisse(a, b, x):
    t = max(0, min(1, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)

def poids(p, defense):
    x, y, z = p
    ax = abs(x)
    c = 'G' if x > 0 else 'D'
    if defense:
        return {'Tete': 1}
    w = {}
    tete = 1 - lisse(-1.55, -1.05, y)
    if z < 2.45 and y > -1.5 and (ax > 0.15):
        h = 1 - lisse(1.75, 2.45, z)
        av = y < 0.35
        q = 'Av' if av else 'Ar'
        pres = 1 - lisse(0.75 if av else 1.0, 1.15 if av else 1.5, abs(y - (-0.85 if av else 1.75)))
        h *= pres
        g = 1 - lisse(1.0, 1.4, z)
        f = 1 - lisse(0.28, 0.5, z)
        w = {q + 'Haut' + c: h * (1 - g), q + 'Bas' + c: h * g * (1 - f), q + 'Pied' + c: h * g * f, 'Corps': 1 - h}
        if y < -1.05 and z > 2.1:
            w = {k_: v * (1 - tete) for k_, v in w.items()}
            w['Tete'] = tete
        if not (y < -1.05 and ax > 0.6 and (z > 2.1)):
            return w
    if y > 2.4 and ax < 0.28 and (z < 3.2):
        t = lisse(2.45, 2.62, y) if z > 2.6 else 1
        q = 1 - lisse(1.85, 2.25, z)
        return {'Queue1': t * (1 - q), 'Queue2': t * q, 'Corps': 1 - t}
    if y < -2.0 and ax < 0.36 and (z < 2.55):
        t = 1 - lisse(2.05, 2.5, z)
        L = [1.0]
        bornes = [1.8, 1.25, 0.7]
        r = [1 - lisse(b - 0.22, b + 0.22, z) for b in bornes]
        return {'Tete': 1 - t, 'Trompe1': t * (1 - r[0]), 'Trompe2': t * r[0] * (1 - r[1]), 'Trompe3': t * r[1] * (1 - r[2]), 'Trompe4': t * r[2]}
    plan = abs(y - (-1.55 + (ax - 0.35) * 0.48))
    if ax > 0.5 and plan < 0.2 and (z > 2.1):
        t = lisse(0.5, 0.95, ax)
        return {'Oreille' + c: t, 'Tete': (1 - t) * max(tete, 0.6), 'Corps': (1 - t) * (1 - max(tete, 0.6))}
    return {'Tete': tete, 'Corps': 1 - tete}

def peser(ob, f):
    G = {}
    for v in ob.data.vertices:
        W = {a: b for a, b in f(v).items() if b > 0.004}
        S = sum(W.values())
        for a, b in W.items():
            if a not in G:
                G[a] = ob.vertex_groups.new(name=a)
            G[a].add([v.index], b / S, 'REPLACE')
att = o.data.attributes.get('defense')
D = [a.value for a in att.data]
peser(o, lambda v: poids(v.co, D[v.index] > 0))
o.data.materials.clear()
o.data.materials.append(MATS['peau']['m'])
o.data.materials.append(MATS['ivoire']['m'])
for p in o.data.polygons:
    p.material_index = 1 if all((D[i] > 0 for i in p.vertices)) else 0
for ob in PIECES:
    ob.data.materials.append(MATS[ob['mat']]['m'])
    g = ob.vertex_groups.new(name=ob['os'])
    g.add(range(len(ob.data.vertices)), 1, 'REPLACE')
corps = [o] + [x for x in PIECES if x['os'] != 'Nacelle']
nac = [x for x in PIECES if x['os'] == 'Nacelle']
for uv in list(o.data.uv_layers):
    o.data.uv_layers.remove(uv)
actif(*corps)
bpy.ops.object.join()
actif(*nac)
bpy.ops.object.join()
nac = nac[0]
nac.name = 'NacelleBois'  # pas « Nacelle » : Godot renommerait l'os du même nom
for ob in (o, nac):
    if not ob.data.uv_layers:
        ob.data.uv_layers.new(name='UVMap')
for ob in (o, nac):
    ob.data.calc_loop_triangles()
    print('TRI', ob.name, len(ob.data.loop_triangles))
actif(o, nac)
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.0015, area_weight=0.3, scale_to_bounds=False)
bpy.ops.object.mode_set(mode='OBJECT')
# --- Cuisson
TAILLE = int(os.environ.get('TAILLE', '2048'))
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = int(os.environ.get('ECH', '8'))
sc.render.bake.margin = 6
ic = bpy.data.images.new('elephant_couleur', TAILLE, TAILLE)
ir = bpy.data.images.new('elephant_relief', TAILLE, TAILLE)
ir.colorspace_settings.name = 'Non-Color'

def cuire(img, typ, entree):
    for k in MATS.values():
        t = k['N'].get('CUIRE') or k['N'].new('ShaderNodeTexImage')
        t.name = 'CUIRE'
        t.image = img
        k['N'].active = t
        k['L'].new(k[entree].outputs[0], k['out'].inputs[0])
    for i, ob in enumerate((o, nac)):
        actif(ob)
        bpy.ops.object.bake(type=typ, use_clear=i == 0, margin=6)
cuire(ic, 'EMIT', 'em')
cuire(ir, 'NORMAL', 'bs')
d = os.path.dirname(SORTIE)
for im, n in ((ic, 'elephant_couleur'), (ir, 'elephant_relief')):
    im.filepath_raw = f'{d}/{n}.png'
    im.file_format = 'PNG'
    im.save()
f = bpy.data.materials.new('elephant_guerre')
f.use_nodes = True
f.use_backface_culling = False
N = f.node_tree.nodes
L = f.node_tree.links
p = next((x for x in N if x.type == 'BSDF_PRINCIPLED'))
p.inputs['Roughness'].default_value = 0.88
p.inputs['Metallic'].default_value = 0
t = N.new('ShaderNodeTexImage')
t.image = ic
L.new(t.outputs[0], p.inputs['Base Color'])
t2 = N.new('ShaderNodeTexImage')
t2.image = ir
nm = N.new('ShaderNodeNormalMap')
L.new(t2.outputs[0], nm.inputs['Color'])
L.new(nm.outputs[0], p.inputs['Normal'])
for ob in (o, nac):
    ob.data.materials.clear()
    ob.data.materials.append(f)
    for q in ob.data.polygons:
        q.material_index = 0
    for v in ob.data.vertices:
        v.co *= K
    ob.parent = arm
    mo = ob.modifiers.new('os', 'ARMATURE')
    mo.object = arm
exec(open(os.path.join(ICI, 'gestes.py'), encoding='utf-8').read())
bpy.ops.export_scene.gltf(filepath=SORTIE, export_format='GLB', export_animation_mode='ACTIONS', export_image_format='WEBP', export_optimize_animation_size=True, export_tangents=False)
print('ECRIT', SORTIE, os.path.getsize(SORTIE))
