"""Fabrique elephant_sauvage.glb : l'éléphant de guerre de la carte d'essai.

Départ : l'éléphant d'Asie du jeu libre 0 A.D. (Wildfire Games, CC-BY-SA 3.0),
https://github.com/0ad/0ad, art/meshes/skeletal/elephant_asian_male.dae
Seule sa forme sert : corps.py l'arrondit et creuse les plis, la peau est calculée ici
avec le cuir « Leather007 » d'ambientCG (CC0). Le fichier fabriqué reste sous CC-BY-SA.
Grandes défenses cerclées de fer, armure de fer et de cuir, nacelle de rondins et de peaux.
Le squelette et les gestes sont ceux de fabriquer.py : elephant.gd ne voit pas la
différence. Avec Blender en module Python (bpy) :

    python3 outils/elephant/fabriquer_sauvage.py <corps>.dae <dossier>/elephant_sauvage.glb

CUIR : le dossier de Leather007_1K-JPG_Displacement.jpg. TAILLE (2048) et ECH (8) : côté
de la texture et finesse du calcul. FACES (12000) : triangles du corps.
"""
import bpy, bmesh, sys, math, os, random
from mathutils import Vector, Matrix
ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, ICI)
from commun import *
from corps import corps
SOURCE, SORTIE = (os.path.abspath(x) for x in sys.argv[-2:])
K = 1.2             # tout est dessiné pour un dos à 4 m, puis agrandi
hasard = random.Random(7)

# --- Le corps : arrondi et sculpté par corps.py.
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
o, fin, AOS, OEIL = corps(SOURCE)
me = o.data
print('BOITE', 'dos', round(max(v.co.z for v in me.vertices if abs(v.co.y - 0.7) < 0.4 and abs(v.co.x) < 0.4), 2), [round(min(v.co[i] for v in me.vertices), 2) for i in range(3)], [round(max(v.co[i] for v in me.vertices), 2) for i in range(3)])
arbre = arbre_de(o)

def touche(p, d):
    h = arbre.ray_cast(Vector(p), Vector(d).normalized())
    return h[0], h[1]

def sur_le_flanc(y, z, cote, axe_z=2.75):
    """Le point de la peau à cette hauteur, ou autour du dos au-dessus de 0,62."""
    h, n = touche((cote * 4, y, z), (-cote, 0, 0))
    return h, n

# --- Fourrures : des mèches effilées, posées par rangs.
def meche(V, F, p, bas, large, dehors, pli):
    travers = bas.cross(dehors).normalized() * large / 2
    i = len(V)
    milieu = p + bas * 0.55 + dehors * pli
    V += [p - travers, p + travers, milieu - travers * 0.7, milieu + travers * 0.7, p + bas + dehors * pli * 0.6]
    F += [[i, i + 1, i + 3, i + 2], [i + 2, i + 3, i + 4]]

def toison(nom, places, mat, os_, long_=(0.18, 0.34), large=(0.07, 0.13), sens=Vector((0, 0.15, -1))):
    V = []
    F = []
    for p, n in places:
        d = (sens + Vector((hasard.uniform(-.25, .25), hasard.uniform(-.25, .25), 0))).normalized()
        d = (d - n * d.dot(n) * 0.85).normalized()
        meche(V, F, p - n * 0.01, d * hasard.uniform(*long_), hasard.uniform(*large), n, hasard.uniform(0.03, 0.08))
    ob = piece(nom, V, F, mat, os_, True)
    a = ob.data.attributes.new('brin', 'INT', 'POINT')   # 0 : pas un brin
    val = []
    for _ in range(len(V) // 5):
        case = 1 + 5 * hasard.randrange(1600)
        val += [case + i for i in range(5)]
    a.data.foreach_set('value', val)
    return ob

def semer(n, y, z, x=(0.0, 4.0), au_dessus=False):
    """n points de la peau, dans ces bornes."""
    L = []
    while len(L) < n:
        ry, s = hasard.uniform(*y), hasard.choice((-1, 1))
        if au_dessus:
            h, no = touche((s * hasard.uniform(*x), ry, 6), (0, 0, -1))
        else:
            h, no = touche((s * 4, ry, hasard.uniform(*z)), (-s, 0, 0))
        if h is None or not z[0] <= h.z <= z[1] or not x[0] <= abs(h.x) <= x[1]:
            n -= 0.02
            continue
        L.append((h, no))
    return L

# --- Le drap : posé sur le dos, puis tombant, le bas en lambeaux.
def drap(nom, y0, y1, bas, ny, nt, ecart, mat, lambeaux=0.0, plis=0.03, fente=0.62):
    V = []
    F = []
    tm = math.radians(80)
    bouts = [bas + hasard.uniform(-lambeaux, lambeaux) for _ in range(2 * (ny + 1))]
    for j in range(ny + 1):
        y = y0 + (y1 - y0) * j / ny
        for i in range(-nt, nt + 1):
            t = abs(i) / nt
            s = 1 if i >= 0 else -1
            ang = min(t / fente, 1) * tm
            d = Vector((s * math.sin(ang), 0, math.cos(ang)))
            h, _ = touche(Vector((0, y, 2.6)) + d * 4, -d)
            p = (h or Vector((0, y, 3.9))) + d * ecart
            if t > fente:
                f = (t - fente) / (1 - fente)
                zb = bouts[2 * j + (s > 0)]
                hb, _ = touche((s * 4, y, max(p.z + (zb - p.z) * f, 1.95)), (-s, 0, 0))
                xb = max(abs(p.x) * (1 - 0.06 * f), abs(hb.x) + ecart if hb and abs(hb.x) < 1.6 else 0)
                p = Vector((s * (xb + plis * f * math.sin(y * 9 + s)), y + 0.02 * f * math.sin(y * 7), p.z + (zb - p.z) * f))
            V.append(p)
    L = 2 * nt + 1
    for j in range(ny):
        for i in range(L - 1):
            F.append([j * L + i, j * L + i + 1, (j + 1) * L + i + 1, (j + 1) * L + i])
    ob = piece(nom, V, F, mat, 'Corps', True)
    return ob, V, L

# Dessous de cuir, plaques de fer par-dessus, peau de bête sur le tout.
CUIR_, _, _ = drap('Cuir', -0.72, 1.66, 1.72, 22, 13, 0.035, 'cuir', lambeaux=0.1)
sur_cuir = arbre_de(CUIR_)
_, VP, LP = drap('Peau de bete', -0.5, 1.42, 2.75, 16, 11, 0.1, 'fourrure', lambeaux=0.16, plis=0.05, fente=0.74)
bord = []
for j in range(17):
    for s in (0, LP - 1):
        for k in range(4):
            a = VP[j * LP + s].lerp(VP[min(j + 1, 16) * LP + s], k / 4)
            bord.append((a + Vector((0, 0, 0.05)), Vector((1 if a.x > 0 else -1, 0, 0))))
for i in range(LP):
    for j, sens in ((0, -1), (16, 1)):
        for k in range(2):
            bord.append((VP[j * LP + i].lerp(VP[j * LP + min(i + 1, LP - 1)], k / 2) + Vector((0, -0.04 * sens, 0)), (Vector((VP[j * LP + i].x, sens * 0.3, 1.0))).normalized()))
toison('Frange', bord * 2, 'fourrure', 'Corps', (0.2, 0.46), (0.035, 0.08))
rangs = []
for j in range(1, 16):
    for i in range(2 * LP):
        q = VP[j * LP + i // 2]
        rangs.append((q + Vector((hasard.uniform(-.06, .06), hasard.uniform(-.08, .08), 0)), Vector((q.x, 0, max(q.z - 2.6, 0.1))).normalized()))
toison('Poil', rangs, 'fourrure', 'Corps', (0.18, 0.38), (0.035, 0.08))

# Écailles de fer sur les flancs : des lames qui se recouvrent, certaines perdues.
def ecaille(l, h, e, c, R, os_):
    """Une lame de fer au bas en pointe, bombée au milieu."""
    C = [(-0.5, 0.5), (0, 0.5), (0.5, 0.5), (0.5, -0.12), (0.27, -0.38), (0, -0.52), (-0.27, -0.38), (-0.5, -0.12)]
    V = [R @ Vector((x * l, 0, z * h)) + c for x, z in C] + [R @ Vector((0, e * 1.9, 0.05 * h)) + c]
    V += [R @ Vector((x * l * 0.86, e, z * h * 0.88)) + c for x, z in C]
    F = []
    for i in range(8):
        k = (i + 1) % 8
        F += [[i, k, 9 + k, 9 + i], [9 + i, 9 + k, 8]]
    return piece('Ecaille', V, F, 'fer', os_)

def lames(y0, y1, z0, z1, pas_y, pas_z, os_, haut=0.3, ecart=0.07, perdues=0.03):
    for s in (1, -1):
        rang = 0
        z = z1
        while z > z0:
            y = y0 + (pas_y / 2 if rang % 2 else 0)
            while y < y1:
                h, n = touche((s * 4, y, z), (-s, 0, 0))
                hc = sur_cuir.ray_cast(Vector((s * 4, y, z)), Vector((-s, 0, 0)))
                if h is not None and hc[0] is not None and abs(hc[0].x) > abs(h.x):   # le cuir pend plus loin que la peau
                    h, n = hc[0], hc[1] * (1 if hc[1].x * s > 0 else -1)
                if h is not None and hasard.random() > perdues:
                    n = (n * Vector((1, 0.5, 0.35))).normalized()
                    bas_ = (Vector((0, 0, -1)) - n * n.z * -1).normalized()
                    R = Matrix((bas_.cross(n), n, -bas_)).transposed() @ Matrix.Rotation(hasard.uniform(-0.05, 0.05), 3, 'Y') @ Matrix.Rotation(0.1, 3, 'X')
                    ecaille(pas_y * 1.04, haut, 0.022, h + n * (ecart + 0.012 * (rang % 2)), R, os_)
                y += pas_y
            z -= pas_z
            rang += 1
lames(-0.62, 1.62, 1.86, 2.75, 0.25, 0.185, 'Corps')
lames(-1.12, -0.66, 2.1, 3.25, 0.2, 0.165, 'Corps', 0.27, perdues=0.0)

def sangle(y, l=0.13, ecart=0.11, mat='cuir'):
    V = []
    F = []
    n = 32
    for dy in (-l / 2, l / 2):
        for i in range(n):
            a = i * 2 * math.pi / n
            d = Vector((math.sin(a), 0, math.cos(a)))
            h, _ = touche(Vector((0, y + dy, 2.5)) + d * 4, -d)
            h = h or Vector((0, y + dy, 2.5)) + d
            V.append(h + d * (0.03 if math.cos(a) < -0.6 else ecart))
    for i in range(n):
        F.append([i, (i + 1) % n, n + (i + 1) % n, n + i])
    ob = piece('Sangle', V, F, mat, 'Corps', True)
    actif(ob)
    m = ob.modifiers.new('e', 'SOLIDIFY')
    m.thickness = 0.03
    bpy.ops.object.modifier_apply(modifier='e')
sangle(-0.28, ecart=0.15)
sangle(1.16, ecart=0.15)

# --- Tête : plaque de front en trois lames de fer, pointes, lanières.
def plaque(nom, z0, z1, large, ecart, os_='Tete', nz=6, nx=8, mat='fer', dx=0.0):
    V = []
    F = []
    for j in range(nz + 1):
        z = z0 + (z1 - z0) * j / nz
        l = large(j / nz)
        for i in range(nx + 1):
            x = (i / nx * 2 - 1) * l + dx
            h, n = touche((x, -5, z), (0, 1, 0))
            V.append((h or Vector((x, -2.3, z))) + (n or Vector((0, -1, 0))) * ecart)
    for j in range(nz):
        for i in range(nx):
            a = j * (nx + 1) + i
            F.append([a, a + 1, a + nx + 2, a + nx + 1])
    ob = piece(nom, V, F, mat, os_, True)
    actif(ob)
    m = ob.modifiers.new('e', 'SOLIDIFY')
    m.thickness = 0.045
    m.offset = -1
    bpy.ops.object.modifier_apply(modifier='e')
    b = ob.modifiers.new('b', 'BEVEL')
    b.width = 0.012
    b.segments = 1
    bpy.ops.object.modifier_apply(modifier='b')
sommet = max(v.co.z for v in me.vertices if v.co.y < -1.5)
ZF = sommet - 0.18
plaque('Front', ZF - 0.62, ZF, lambda t: 0.36 - 0.14 * abs(t - 0.45), 0.075)
plaque('Chanfrein', ZF - 1.1, ZF - 0.56, lambda t: 0.17 + 0.16 * t, 0.06)
plaque('Trompe', ZF - 1.5, ZF - 1.05, lambda t: 0.13 + 0.05 * t, 0.05, 'Trompe1')
for x, z, l in ((0, ZF - 0.12, 0.42), (0.2, ZF - 0.3, 0.3), (-0.2, ZF - 0.3, 0.3), (0, ZF - 0.52, 0.34), (0, ZF - 0.86, 0.24)):
    h, n = touche((x, -5, z), (0, 1, 0))
    tour('Pointe', [(0.075, 0), (0.06, 0.03), (0.045, l * 0.3), (0.003, l)], h + n * 0.06, (n + Vector((0, -0.6, 0.35))).normalized(), 'fer', 'Tete', 8)
for z in (ZF - 0.16, ZF - 0.68):
    V = []
    F = []
    P = []
    for i in range(-9, 10):
        a = i / 9 * math.radians(118)
        d = Vector((math.sin(a), -math.cos(a), 0))
        h, n = touche(Vector((0, -1.75, z + 0.1 * abs(i) / 9)) + d * 4, -d)
        if h is not None and abs(h.x) < 0.85:
            P.append((h, n))
    for h, n in P:
        V += [h + n * 0.03 + Vector((0, 0, 0.055)), h + n * 0.03 - Vector((0, 0, 0.055))]
    F = [[2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2] for i in range(len(P) - 1)]
    piece('Laniere', V, F, 'cuir', 'Tete', True)

# --- Défenses : longues, recourbées, cerclées de fer, la pointe ferrée.
def courbe(t, s):
    P = [Vector((0.33, -2.5, 2.5)), Vector((0.5, -2.9, 1.72)), Vector((0.8, -3.42, 1.62)), Vector((0.66, -3.55, 2.36))]
    u = 1 - t
    p = P[0] * u ** 3 + P[1] * 3 * u * u * t + P[2] * 3 * u * t * t + P[3] * t ** 3
    return Vector((p.x * s, p.y, p.z))
for s in (1, -1):
    T = [i / 18 for i in range(19)]
    rayon = lambda t: 0.15 * (1 - t) ** 0.55 * (1 - 0.15 * t) + 0.012
    tube('Defense', [courbe(t, s) for t in T], [rayon(t) for t in T], 'ivoire', 'Tete', 12)
    for t, l in ((0.3, 0.07), (0.42, 0.045), (0.6, 0.06), (0.72, 0.04)):
        d = (courbe(t + 0.02, s) - courbe(t - 0.02, s)).normalized()
        r = rayon(t)
        tour('Cercle', [(r, -l), (r * 1.2, -l * 0.8), (r * 1.2, l * 0.8), (r, l)], courbe(t, s), d, 'fer', 'Tete', 12)
    T = [0.8 + i / 40 for i in range(9)]
    tube('Pointe ferree', [courbe(t, s) for t in T], [rayon(t) * 1.25 + 0.006 for t in T[:-1]] + [0.004], 'fer', 'Tete', 10)

# --- Jambes de devant : cuir lacé et bandes de fer.
for s, c in ((1, 'G'), (-1, 'D')):
    for z, l, mat, e_ in ((1.02, 0.5, 'cuir', 0.03), (1.24, 0.07, 'fer', 0.055), (0.8, 0.07, 'fer', 0.055), (1.02, 0.06, 'fer', 0.05)):
        V = []
        F = []
        n = 16
        cx = AOS['Forearm_L'][0] * s
        cy = AOS['Forearm_L'][1]
        for dz in (-l / 2, l / 2):
            for i in range(n):
                a = i * 2 * math.pi / n
                d = Vector((math.cos(a), math.sin(a), 0))
                h, _ = touche(Vector((cx, cy, z + dz)) + d * 0.75, -d)
                if h is None or (h - Vector((cx, cy, z + dz))).length > 0.62:
                    h = Vector((cx, cy, z + dz)) + d * 0.34
                V.append(h + d * e_)
        for i in range(n):
            F.append([i, (i + 1) % n, n + (i + 1) % n, n + i])
        ob = piece('Jambiere', V, F, mat, 'AvBas' + c, True)
        actif(ob)
        m = ob.modifiers.new('e', 'SOLIDIFY')
        m.thickness = 0.03
        bpy.ops.object.modifier_apply(modifier='e')

# --- Crinière : une bête à moitié sauvage.
haut_du_crane = semer(210, (-2.55, -1.5), (sommet - 0.55, sommet + 0.1), (0.0, 0.45), True)
toison('Crane', haut_du_crane, 'poil', 'Tete', (0.12, 0.28), (0.015, 0.035), Vector((0, 0.8, -0.35)))
toison('Nuque', semer(280, (-1.6, -0.5), (3.2, 4.4), (0.0, 0.5), True), 'poil', 'Corps', (0.16, 0.36), (0.02, 0.05), Vector((0, 0.35, -0.9)))
toison('Poitrail', semer(170, (-1.35, -0.8), (1.7, 2.3), (0.15, 1.2)), 'poil', 'Corps', (0.16, 0.4), (0.02, 0.05))

# --- Nacelle : rondins, cordes, pieux, peaux. Même plancher et même place qu'avant.
Z = 4.06
def rondin(a, b, r, mat='bois', n=8):
    a, b = Vector(a), Vector(b)
    m = 5
    P = [a.lerp(b, i / m) + Vector((hasard.uniform(-.012, .012), hasard.uniform(-.012, .012), hasard.uniform(-.012, .012))) for i in range(m + 1)]
    return tube('Rondin', P, [r * hasard.uniform(0.86, 1.1) for _ in P], mat, 'Nacelle', n)
for s in (1, -1):
    rondin((s * 0.62, -0.78, Z - 0.1), (s * 0.62, 1.78, Z - 0.1), 0.095)
for y in (-0.5, 0.5, 1.5):
    rondin((-1.0, y, Z - 0.02), (1.0, y, Z - 0.02), 0.07)
for i in range(9):
    pave('Plancher', (-0.72 + i * 0.18, 0.5 + hasard.uniform(-.04, .04), Z + 0.05), (0.165, 2.3 + hasard.uniform(-.08, .08), 0.045), 'bois', 'Nacelle', bis=0.012)
for s in (1, -1):
    for y in (-0.62, 0.5, 1.62):
        rondin((s * 0.86, y, Z - 0.12), (s * 0.9, y, Z + 0.98 + hasard.uniform(0, 0.12)), 0.06)
    for k in range(4):
        rondin((s * 0.88, -0.74, Z + 0.15 + k * 0.19), (s * 0.88, 1.74, Z + 0.15 + k * 0.19), 0.065, n=7)
    # Pieux taillés, vers le dehors.
    for y in (-0.38, -0.06, 0.24, 0.78, 1.1, 1.4):
        a = Vector((s * 0.96, y, Z + 0.12))
        b = a + Vector((s * 0.26, hasard.uniform(-.05, .05), 0.98 + hasard.uniform(-.1, .1)))
        tube('Pieu', [a, a.lerp(b, 0.8), b], [0.05, 0.047, 0.004], 'bois', 'Nacelle', 6)
    # Bouclier rond du Nord : planches, cercle et bosse de fer.
    for y in (0.08, 1.02):
        q = (Vector((s, 0, 0.24))).normalized()
        c = Vector((s * 1.13, y, Z + 0.42))
        tour('Bouclier', [(0.36, 0), (0.36, 0.035), (0.05, 0.05)], c, q, 'bouclier', 'Nacelle', 18, False)
        tour('Cerclage', [(0.345, 0.0), (0.385, 0.0), (0.385, 0.05), (0.34, 0.055), (0.335, 0.03)], c, q, 'fer', 'Nacelle', 18)
        tour('Umbo', [(0.12, 0.03), (0.11, 0.07), (0.06, 0.12), (0.01, 0.135)], c, q, 'fer', 'Nacelle', 12)
for y, n in ((-0.68, 2), (1.68, 4)):
    for k in range(n):
        rondin((-0.96, y, Z + 0.15 + k * 0.19), (0.96, y, Z + 0.15 + k * 0.19), 0.062, n=7)
# Cordes aux six coins.
for s in (1, -1):
    for y in (-0.64, 0.5, 1.64):
        for z in (Z - 0.05, Z + 0.3, Z + 0.7):
            P = [Vector((s * 0.88 + 0.105 * math.cos(a), y + 0.105 * math.sin(a), z + 0.03 * a / 3.14)) for a in [i * math.pi / 4 for i in range(25)]]
            tube('Corde', P, [0.017] * len(P), 'corde', 'Nacelle', 5)
# Peaux jetées sur les bords.
def peau_jetee(y0, y1, s, dehors, dedans):
    V = []
    F = []
    ny = 7
    for j in range(ny + 1):
        y = y0 + (y1 - y0) * j / ny
        b = dehors + hasard.uniform(-.1, .1)
        for x, z in ((0.79, Z + 0.86 - dedans), (0.8, Z + 0.8), (0.88, Z + 0.86), (0.985, Z + 0.8), (1.0, Z + 0.8 - b * 0.5), (1.02 + 0.03 * math.sin(j * 2), Z + 0.8 - b)):
            V.append(Vector((s * x, y, z)))
    for j in range(ny):
        for i in range(5):
            a = j * 6 + i
            F.append([a, a + 1, a + 7, a + 6])
    piece('Peau jetee', V, F, 'fourrure', 'Nacelle', True)
    P = [(V[j * 6 + i].lerp(V[min(j + 1, ny) * 6 + i], u), Vector((s, 0, 0.3)).normalized()) for j in range(ny + 1) for i in (3, 4, 5) for u in (0, 0.25, 0.5, 0.75)]
    toison('Poil jete', P, 'fourrure', 'Nacelle', (0.14, 0.32), (0.035, 0.08))
peau_jetee(-0.5, 0.2, 1, 0.34, 0.2)
peau_jetee(0.95, 1.6, -1, 0.38, 0.2)
# Deux étendards de cuir déchiré, sur des perches à cornes.
for s in (1, -1):
    rondin((s * 0.86, 1.72, Z + 0.1), (s * 0.95, 1.8, Z + 2.3), 0.034, n=6)
    for c in (1, -1):
        P = [Vector((s * 0.95 + c * (0.02 + 0.3 * math.sin(u * 1.5)), 1.8, Z + 2.2 + 0.34 * u ** 1.7)) for u in [i / 7 for i in range(8)]]
        tube('Corne', P, [0.042 * (1 - i / 7.6) + 0.004 for i in range(8)], 'ivoire', 'Nacelle', 7)
    V = []
    F = []
    for j in range(7):
        bas = hasard.uniform(0.75, 1.15)
        for i in range(7):
            V.append(Vector((s * 0.95 + (j / 6 - 0.5) * 0.46, 1.84 + 0.05 * math.sin(i * 1.1 + s + j * 0.5) * i / 6, Z + 2.14 - i / 6 * bas)))
    for j in range(6):
        for i in range(6):
            a = j * 7 + i
            F.append([a, a + 1, a + 8, a + 7])
    piece('Etendard', V, F, 'etendard', 'Nacelle', True)

# L'œil, au fond de son orbite.
p = Vector(OEIL)
for s in (1, -1):
    h, n = touche((s * 4, p.y, p.z), (-s, 0, 0))
    if s == 1:   # où la lumière s'y reflète : vers le haut et l'avant
        REFLET = h - n * 0.018 + (n + Vector((0, -0.35, 0.55))).normalized() * 0.062
    b = bmesh.new()
    bmesh.ops.create_uvsphere(b, u_segments=10, v_segments=8, radius=0.062)
    b.verts.index_update()
    piece('Oeil', [v.co + h - n * 0.018 for v in b.verts], [[v.index for v in f.verts] for f in b.faces], 'oeil', 'Tete', True)
    b.free()

# --- Matières. Les balafres : des traits de point en point, sur la peau.
def balafre(k, a, b, large, i, nb):
    """Distance au segment, bord irrégulier : 1 au milieu de la balafre."""
    N, L = k.N, k.L
    def vec(op, x, y=None):
        n = N.new('ShaderNodeVectorMath')
        n.operation = op
        for i, v in enumerate((x, y)):
            if v is None:
                continue
            if hasattr(v, 'is_output'):
                L.new(v, n.inputs[i])
            else:
                n.inputs[i].default_value = v
        return n
    ab = b - a
    pa = vec('SUBTRACT', k.tordu, a).outputs[0]
    t = k.math('DIVIDE', vec('DOT_PRODUCT', pa, ab).outputs[1], ab.length_squared)
    c = N.new('ShaderNodeClamp')
    L.new(t, c.inputs[0])
    m = N.new('ShaderNodeVectorMath')
    m.operation = 'SCALE'
    m.inputs[0].default_value = ab
    L.new(c.outputs[0], m.inputs['Scale'])
    dist = vec('LENGTH', vec('SUBTRACT', pa, m.outputs[0]).outputs[0]).outputs[1]
    fin = k.math('MULTIPLY', k.math('SUBTRACT', 1.0, k.math('POWER', k.math('ABSOLUTE', k.math('SUBTRACT', k.math('MULTIPLY', k.math('ADD', c.outputs[0], i), 2.0 / nb), 1.0)), 3.0)), large)
    return k.rampe(k.math('DIVIDE', dist, k.math('ADD', fin, 0.004)), (0.0, 1.0), (0.55, 0.9), (1.0, 0.0))
k = Matiere('peau')
cuir_ = bpy.data.images.load(os.path.join(os.environ.get('CUIR', ICI), 'Leather007_1K-JPG_Displacement.jpg'))
cuir_.colorspace_settings.name = 'Non-Color'
def craquelures(ech, tourne=0.0):
    """Le réseau de rides fines : 0 au fond, 1 dessus. ech : carreaux par mètre."""
    m = k.N.new('ShaderNodeMapping')
    m.inputs['Scale'].default_value = (ech, ech, ech)
    m.inputs['Rotation'].default_value = (tourne, tourne * 0.7, tourne * 1.3)
    k.L.new(k.g.outputs['Position'], m.inputs[0])
    t = k.N.new('ShaderNodeTexImage')
    t.image = cuir_
    t.projection = 'BOX'
    t.projection_blend = 0.35
    k.L.new(m.outputs[0], t.inputs[0])
    return k.rampe(t.outputs[0], (0.36, 0.0), (0.47, 0.55), (0.6, 1.0))   # ce relief va de 0,38 à 0,70
def tenu(nom):
    a = k.N.new('ShaderNodeAttribute')
    a.attribute_name = nom
    return a.outputs['Fac']
b_ = k.N.new('ShaderNodeTexNoise')
b_.inputs['Scale'].default_value = 5.0
k.L.new(k.g.outputs['Position'], b_.inputs['Vector'])
e_ = k.N.new('ShaderNodeVectorMath')
e_.operation = 'SCALE'
e_.inputs['Scale'].default_value = 0.12
k.L.new(b_.outputs[1], e_.inputs[0])
t_ = k.N.new('ShaderNodeVectorMath')
t_.operation = 'ADD'
k.L.new(k.g.outputs['Position'], t_.inputs[0])
k.L.new(e_.outputs[0], t_.inputs[1])
k.tordu = t_.outputs[0]
SCARS = []
for y, z, dy, dz, l, s in ((-1.78, 3.3, 0.5, -0.5, .035, 1), (-1.66, 3.42, 0.52, -0.42, .03, 1), (-1.5, 3.5, 0.5, -0.4, .026, 1), (-1.9, 3.2, 0.2, -0.7, .04, -1),
                           (1.7, 3.3, 0.35, -0.9, .045, 1), (1.88, 3.35, 0.32, -0.85, .035, 1), (1.75, 2.5, 0.4, -0.5, .03, -1), (1.8, 3.2, 0.3, -1.0, .05, -1),
                           (-0.9, 1.9, 0.25, -0.6, .035, 1), (-1.05, 1.75, 0.3, -0.4, .03, -1), (1.55, 1.6, 0.3, -0.5, .035, 1), (1.6, 1.7, 0.35, -0.45, .03, -1), (-0.85, 3.5, 0.3, -0.5, .03, -1)):
    SCARS.append(([touche((s * 4, y + dy * i / 5, z + dz * i / 5), (-s, 0, 0))[0] for i in range(6)], l * 1.25))
for a, b, l in (((0.16, -5, 2.5), (-0.12, -5, 2.1), .03), ((-0.1, -5, 1.75), (0.12, -5, 1.45), .028)):
    SCARS.append(([touche(Vector(a).lerp(Vector(b), i / 5), (0, 1, 0))[0] for i in range(6)], l))
cicatrice = None
DEC = Vector((.06, .06, .06))   # le milieu du bruit qui tord la peau
for P_, l in SCARS:
    for i in range(5):
        if P_[i] and P_[i + 1] and abs(P_[i].x - P_[i + 1].x) < 0.3:
            q = balafre(k, P_[i] + DEC, P_[i + 1] + DEC, l, i, 5)
            cicatrice = q if cicatrice is None else k.math('MAXIMUM', cicatrice, q)
fines, larges = craquelures(1.3), craquelures(0.48, 0.6)
creux, ongle = tenu('creux'), tenu('ongle')
grain = k.math('MULTIPLY', fines, k.math('ADD', k.math('MULTIPLY', larges, 0.6), 0.4))
peau = k.rampe(k.math('ADD', k.math('MULTIPLY', k.bruit(1.3, 6, 0.65), 0.65), k.math('MULTIPLY', k.bruit(7, 5, 0.7), 0.35)), (0.3, '2e2721'), (0.5, '423930'), (0.7, '544a3f'))
peau = k.mel(peau, k.rampe(grain, (0.0, '97938e'), (0.45, 'd2ccc4'), (1.0, 'ffffff')), 0.95, 'MULTIPLY')
peau = k.mel(peau, '1a1511', k.math('MULTIPLY', creux, 0.8))
# La peau se décolore par taches, sur les oreilles et la trompe.
rose = k.math('MULTIPLY', k.math('MULTIPLY', k.math('MAXIMUM', tenu('oreille'), tenu('trompe')), k.rampe(k.bruit(2.0, 3), (0.48, 0.0), (0.68, 1.0))), k.rampe(k.bruit(34, 3), (0.45, 0.0), (0.58, 0.32)))
peau = k.mel(peau, '8a6a5c', rose)
# Rose gris là où la peau est la plus fine : bord des oreilles, tour de l'œil, bout de la trompe.
peau = k.mel(peau, '86675f', k.math('MULTIPLY', tenu('fine'), k.rampe(k.math('ADD', k.math('MULTIPLY', k.bruit(30, 4), 0.5), k.math('MULTIPLY', k.bruit(6, 4), 0.5)), (0.36, 0.12), (0.62, 0.75))))
# Poussière claire sur le dessus, boue séchée jusqu'aux genoux.
haut_ = k.N.new('ShaderNodeSeparateXYZ')
k.L.new(k.g.outputs['Normal'], haut_.inputs[0])
peau = k.mel(peau, '7a705f', k.math('MULTIPLY', k.rampe(haut_.outputs[2], (0.2, 0.0), (0.9, 0.5)), k.math('MULTIPLY', grain, k.rampe(k.bruit(3, 5), (0.35, 0.2), (0.7, 1.0)))))
peau = k.mel(peau, '5c4a35', k.math('MULTIPLY', k.rampe(k.Z, (0.0, 0.8), (0.4, 0.4), (0.9, 0.0)), k.rampe(k.bruit(2.2, 5, 0.7), (0.35, 0.1), (0.65, 1.0))))
peau = k.mel(peau, k.rampe(k.bruit(9, 4), (0.3, '5b4f40'), (0.7, '84765f')), k.math('MULTIPLY', ongle, 0.7))
bordure = k.rampe(cicatrice, (0.0, 0.0), (0.25, 1.0), (0.6, 0.6), (1.0, 0.0))
peau = k.mel(peau, '2b1a16', k.math('MULTIPLY', bordure, 0.7))
peau = k.mel(peau, k.rampe(k.bruit(26, 4), (0.35, '5a4239'), (0.65, '7d6254')), k.rampe(cicatrice, (0.35, 0.0), (0.8, 0.85)))
relief = k.math('ADD', k.math('MULTIPLY', k.math('MULTIPLY', grain, 0.55), k.math('SUBTRACT', 1.0, k.math('MULTIPLY', ongle, 0.9))), k.math('MULTIPLY', k.bruit(40, 3), 0.06))
k.finir(peau, k.math('SUBTRACT', relief, k.math('MULTIPLY', cicatrice, 0.6)), 1.0, 0.008)

k = Matiere('ivoire')
fil = k.bruit(6, 5, 0.65, k.etire(1, 0.35, 1))
k.finir(k.mel(k.rampe(fil, (0.3, '54432c'), (0.55, '86734f'), (0.78, 'a99a76')), '2a1f14', k.rampe(k.bruit(7, 7, 0.8), (0.42, 0.0), (0.62, 0.85))), fil, 0.5, 0.012)
k = Matiere('fer')
rouille = k.rampe(k.bruit(5, 7, 0.78), (0.5, 0.0), (0.66, 0.85))
coups = k.bruit(16, 5, 0.7)
fer = k.mel(k.rampe(k.bruit(9, 6, 0.7), (0.3, '252527'), (0.55, '4c4b4a'), (0.78, '87837c')), k.rampe(k.bruit(22, 5), (0.35, '3b2014'), (0.65, '6e3c20')), rouille)
k.finir(fer, k.math('ADD', coups, k.math('MULTIPLY', rouille, 0.4)), 0.7, 0.016)
k = Matiere('cuir')
grain = k.voro(28)
k.finir(k.mel(k.rampe(k.bruit(6, 6, 0.7), (0.3, '1a100a'), (0.55, '3a2517'), (0.75, '5b3e28')), '7a624a', k.rampe(k.bruit(13, 6, 0.8), (0.58, 0.0), (0.72, 0.55))), k.math('ADD', k.bruit(12, 5), k.math('MULTIPLY', grain, 2.0)), 0.7, 0.012)
k = Matiere('fourrure')
brins = k.bruit(9, 6, 0.75, k.etire(6, 6, 0.9))
k.finir(k.mel(k.rampe(brins, (0.28, '19110b'), (0.5, '4b3725'), (0.72, '8f7455')), k.rampe(k.bruit(2.2, 3), (0.4, '2a1d13'), (0.65, '6b533a')), 0.35), brins, 1.0, 0.03)
k = Matiere('poil')
brins = k.bruit(12, 5, 0.7, k.etire(6, 4, 1))
k.finir(k.rampe(brins, (0.3, '0e0a08'), (0.55, '2c211a'), (0.75, '4f4034')), brins, 0.9, 0.02)
k = Matiere('bois')
fil = k.bruit(5, 6, 0.7, k.etire(8, 0.8, 8))
k.finir(k.mel(k.rampe(fil, (0.28, '18110c'), (0.5, '3f3024'), (0.74, '6d5844')), '55594a', k.rampe(k.bruit(3, 5), (0.55, 0.0), (0.75, 0.35))), fil, 1.0, 0.022)
k = Matiere('corde')
k.finir(k.rampe(k.bruit(30, 4), (0.3, '3b2f1f'), (0.7, '7d6a4b')), k.bruit(45, 2), 0.8, 0.01)
k = Matiere('bouclier')
fil = k.bruit(5, 6, 0.7, k.etire(8, 8, 1.2))
planche = k.rampe(k.math('PINGPONG', k.Y, 0.075), (0.0, 0.0), (0.01, 1.0))
k.finir(k.mel(k.mel(k.rampe(fil, (0.3, '20160f'), (0.6, '4d3a28'), (0.8, '6f573e')), '3d1613', k.rampe(k.bruit(5, 6, 0.8), (0.5, 0.0), (0.6, 0.55))), '0d0907', k.rampe(planche, (0.0, 0.9), (1.0, 0.0))), k.math('MULTIPLY', fil, planche), 0.9, 0.02)
k = Matiere('etendard')
k.finir(k.mel(k.rampe(k.bruit(5, 6, 0.7), (0.3, '1c1210'), (0.6, '40221d'), (0.8, '5b3a30')), '110b0a', k.rampe(k.bruit(12, 5, 0.8), (0.56, 0.0), (0.66, 0.8))), k.bruit(22, 5), 0.5, 0.012)
k = Matiere('oeil')
ecarts = [k.math('POWER', k.math('SUBTRACT', a, b), 2.0) for a, b in zip((k.math('ABSOLUTE', k.X), k.Y, k.Z), REFLET)]
loin_ = k.math('SQRT', k.math('ADD', k.math('ADD', ecarts[0], ecarts[1]), ecarts[2]))
k.finir(k.mel(k.mel('120a05', '4a2a10', k.bruit(20)), 'b9b4aa', k.rampe(loin_, (0.009, 0.8), (0.02, 0.0))), k.bruit(1), 0, 0.001)

# --- Squelette : les mêmes os que l'éléphant de fabriquer.py, tous vers le haut.
j = lambda n: tuple(AOS[n])
OS = {'Racine': ((0, 0, 0), None), 'Corps': ((0, 1.2, 2.9), 'Racine'), 'Nacelle': ((0, 0.5, 3.95), 'Corps'), 'Tete': (tuple(AOS['Head'] * [0, 1, 1] + [0, 0.75, -0.05]), 'Corps'),
      'Trompe1': (j('Trunk_1'), 'Tete'), 'Trompe2': (j('Trunk_3'), 'Trompe1'), 'Trompe3': (j('Trunk_5'), 'Trompe2'), 'Trompe4': (j('Trunk_7'), 'Trompe3'),
      'OreilleG': (j('Ear_1_L'), 'Tete'), 'OreilleD': (j('Ear_1_R'), 'Tete'), 'Queue1': (j('Tail_1'), 'Corps'), 'Queue2': (j('Tail_4'), 'Queue1')}
for c, s in (('G', 'L'), ('D', 'R')):
    OS['AvHaut' + c] = (j('Arm_' + s), 'Corps')
    OS['AvBas' + c] = (j('Forearm_' + s), 'AvHaut' + c)
    OS['AvPied' + c] = (j('Hand_' + s), 'AvBas' + c)
    OS['ArHaut' + c] = (j('Leg_' + s), 'Corps')
    OS['ArBas' + c] = (j('Shin_' + s), 'ArHaut' + c)
    OS['ArPied' + c] = (j('Foot_' + s), 'ArBas' + c)
arm = bpy.data.objects.new('Squelette', bpy.data.armatures.new('Squelette'))
sc.collection.objects.link(arm)
actif(arm)
bpy.ops.object.mode_set(mode='EDIT')
for n, (p, _) in OS.items():
    b = arm.data.edit_bones.new(n)
    b.head = Vector(p) * K
    b.tail = b.head + Vector((0, 0, 0.25))
    b.roll = 0
for n, (_, p) in OS.items():
    if p:
        arm.data.edit_bones[n].parent = arm.data.edit_bones[p]
bpy.ops.object.mode_set(mode='OBJECT')

def nos_os():
    """Pour chaque os de départ : le nôtre, ou deux avec leurs parts."""
    D = {a: {'Corps': 1} for a in AOS}
    D.update({'Head': {'Tete': 1}, 'Maxila_1': {'Tete': 1}, 'Maxila_2': {'Tete': 1}, 'Vertebrae_Cervical': {'Corps': 0.55, 'Tete': 0.45}})
    parts = ({'Tete': 0.5, 'Trompe1': 0.5}, {'Trompe1': 1}, {'Trompe1': 0.35, 'Trompe2': 0.65}, {'Trompe2': 1}, {'Trompe2': 0.35, 'Trompe3': 0.65}, {'Trompe3': 1}, {'Trompe3': 0.35, 'Trompe4': 0.65})
    for i in range(1, 12):
        D[f'Trunk_{i}'] = parts[min(i, 8) - 1] if i < 8 else {'Trompe4': 1}
    for i in range(1, 8):
        D[f'Tail_{i}'] = {'Queue1' if i < 4 else 'Queue2': 1}
    for l, c in (('L', 'G'), ('R', 'D')):
        D[f'Ear_1_{l}'] = {'Oreille' + c: 0.5, 'Tete': 0.5}
        D[f'Ear_2_{l}'] = D[f'Ear_3_{l}'] = {'Oreille' + c: 1}
        D[f'Thigh_{l}'] = {'Corps': 0.6, 'ArHaut' + c: 0.4}
        for a, b in (('Arm', 'AvHaut'), ('Forearm', 'AvBas'), ('Hand', 'AvPied'), ('HandIK', 'AvPied'), ('Leg', 'ArHaut'), ('Shin', 'ArBas'), ('Foot', 'ArPied')):
            D[f'{a}_{l}'] = {b + c: 1}
    return D
TABLE = nos_os()
noms = [g.name for g in o.vertex_groups]
poids = []
seuls = 0
for v in me.vertices:
    W = {}
    for g in v.groups:
        for a, part in TABLE.get(noms[g.group], {'Corps': 1}).items():
            W[a] = W.get(a, 0) + part * g.weight
    if sum(W.values()) < 0.01:
        seuls += 1
        W = {'Corps': 1}
    poids.append(W)
print('SANS POIDS', seuls, 'OS INCONNUS', sorted({noms[g.group] for v in me.vertices for g in v.groups if noms[g.group] not in TABLE}))
o.vertex_groups.clear()
for v, W in zip(me.vertices, poids):
    S = sum(W.values())
    for a, b in W.items():
        if b / S > 0.004:
            (o.vertex_groups.get(a) or o.vertex_groups.new(name=a)).add([v.index], b / S, 'REPLACE')
for x in list(bpy.data.objects):
    if x not in PIECES and x not in (o, fin, arm):
        bpy.data.objects.remove(x, do_unlink=True)

fin.data.materials.clear()
fin.data.materials.append(MATS['peau'].m)
for ob in PIECES:
    ob.data.materials.append(MATS[ob['mat']].m)
    ob.vertex_groups.new(name=ob['os']).add(range(len(ob.data.vertices)), 1, 'REPLACE')
nac = [x for x in PIECES if x['os'] == 'Nacelle']
har = [x for x in PIECES if x['os'] != 'Nacelle']
for L_ in (nac, har):
    actif(*L_)
    bpy.ops.object.join()
nac, har = nac[0], har[0]
nac.name = 'NacelleBois'  # pas « Nacelle » : Godot renommerait l'os du même nom
har.name = 'Harnais'
TOUS = (o, har, nac)
for ob in TOUS:
    ob.data.uv_layers.new(name='UVMap')
    u = ob.data.uv_layers['UVMap']
    ob.data.uv_layers.active = u
    u.active_render = True
    ob.data.calc_loop_triangles()
    print('TRI', ob.name, len(ob.data.loop_triangles))

def deplier(*L_):
    actif(*L_)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.0015, area_weight=0.3, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode='OBJECT')
for a in [a.name for a in o.data.attributes if a.data_type == 'FLOAT' and not a.is_internal and not a.is_required]:
    o.data.attributes.remove(o.data.attributes[a])
actif(o)
m = o.modifiers.new('moins', 'DECIMATE')
m.ratio = min(1.0, int(os.environ.get('FACES', '12000')) / len(o.data.loop_triangles))
bpy.ops.object.modifier_apply(modifier='moins')
for p in o.data.polygons:
    p.use_smooth = True
print('CORPS DU JEU', len(o.data.polygons))
deplier(o)
# Les brins se partagent 1 600 cases, dans la bande de droite ; le reste garde la place.
brins_ = {}
for ob in (har, nac):
    a = ob.data.attributes.get('brin')
    brins_[ob.name] = [d.value for d in a.data] if a else [0] * len(ob.data.vertices)
    for q in ob.data.polygons:
        q.hide = brins_[ob.name][q.vertices[0]] > 0
actif(har, nac)
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.001, area_weight=0.3, scale_to_bounds=False)
bpy.ops.object.mode_set(mode='OBJECT')
BANDE = 0.16
COIN = ((0.1, 0.05), (0.9, 0.05), (0.2, 0.55), (0.8, 0.55), (0.5, 0.95))
for ob in (har, nac):
    u = ob.data.uv_layers['UVMap'].data
    for l in ob.data.loops:
        b_ = brins_[ob.name][l.vertex_index] - 1
        if b_ < 0:
            u[l.index].uv.x *= 1 - BANDE
        else:
            c, (x, y) = b_ // 5, COIN[b_ % 5]
            u[l.index].uv = (1 - BANDE + (c % 20 + x) / 20 * BANDE, (c // 20 + y) / 80)
    for q in ob.data.polygons:
        q.hide = False

# --- Cuisson
TAILLE = int(os.environ.get('TAILLE', '2048'))
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = int(os.environ.get('ECH', '8'))
def cuire_tout(nom, objets, taille, matiere_=None):
    """Couleur, relief et, pour le harnachement, rugosité et métal ; rend la matière du jeu."""
    D = {}
    for suite, sorte, entree in (('couleur', 'EMIT', 'em'), ('relief', 'NORMAL', 'bs')) + ((('matiere', 'EMIT', 'orm'),) if matiere_ else ()):
        im = bpy.data.images.new(nom + '_' + suite, taille, taille)
        im.generated_color = (0.1, 0.085, 0.07, 1) if suite == 'couleur' else (0.5, 0.5, 1, 1)
        if suite != 'couleur':
            im.colorspace_settings.name = 'Non-Color'
        cuire(im, sorte, entree, objets, fin if o in objets else None)
        im.filepath_raw = f'{os.path.dirname(SORTIE)}/{nom}_{suite}.png'
        im.file_format = 'PNG'
        im.save()
        D[suite] = im
    f = bpy.data.materials.new('elephant_' + nom)
    f.use_nodes = True
    f.use_backface_culling = False
    N, L = f.node_tree.nodes, f.node_tree.links
    p = next(x for x in N if x.type == 'BSDF_PRINCIPLED')
    p.inputs['Roughness'].default_value = 0.8
    p.inputs['Metallic'].default_value = 0
    def image_(k_):
        t = N.new('ShaderNodeTexImage')
        t.image = D[k_]
        return t.outputs[0]
    L.new(image_('couleur'), p.inputs['Base Color'])
    nm = N.new('ShaderNodeNormalMap')
    nm.uv_map = 'UVMap'
    L.new(image_('relief'), nm.inputs['Color'])
    L.new(nm.outputs[0], p.inputs['Normal'])
    if matiere_:
        sp = N.new('ShaderNodeSeparateColor')
        L.new(image_('matiere'), sp.inputs[0])
        L.new(sp.outputs[1], p.inputs['Roughness'])
        L.new(sp.outputs[2], p.inputs['Metallic'])
    return f
METAL = {'fer': (0.52, 0.75), 'cuir': (0.68, 0), 'ivoire': (0.5, 0), 'oeil': (0.08, 0)}
for n_, k in MATS.items():
    k.orm = k.N.new('ShaderNodeEmission')
    ru, me_ = METAL.get(n_, (0.92, 0))
    k.orm.inputs[0].default_value = (1, ru, me_, 1)
FINALE = {o.name: cuire_tout('peau', (o,), TAILLE)}
bpy.data.objects.remove(fin, do_unlink=True)
o.data.materials.clear()
o.data.materials.append(MATS['peau'].m)
FINALE.update({har.name: cuire_tout('harnais', (har, nac), TAILLE, True)})
FINALE[nac.name] = FINALE[har.name]
for ob in TOUS:
    if ob.data.uv_layers.get('Photo'):
        ob.data.uv_layers.remove(ob.data.uv_layers['Photo'])
    if ob.data.attributes.get('brin'):
        ob.data.attributes.remove(ob.data.attributes['brin'])
    ob.data.materials.clear()
    ob.data.materials.append(FINALE[ob.name])
    for q in ob.data.polygons:
        q.material_index = 0
    for v in ob.data.vertices:
        v.co *= K
    ob.parent = arm
    ob.modifiers.new('os', 'ARMATURE').object = arm
exec(open(os.path.join(ICI, 'gestes.py'), encoding='utf-8').read())
# Son étourdissement à lui : les genoux plient, la tête pend et se secoue.
def genoux(t):
    c = S(t)
    P = {'Corps': (6.5 + 1.5 * S(t * 2), 0, 4.5 * c, 0.14 * c, 0, 0.04 * S(t * 2)), 'Tete': (17 + 4 * S(t * 2), 9 * c + 12 * S(t * 4) * max(0, S(t, 0.1)), 9 * c + 5 * S(t * 4) * max(0, S(t, 0.1))),
         'Nacelle': (0, 0, -4 * S(t, -0.1)), 'OreilleG': (0, 10 + 12 * S(t * 4, -0.05), 0), 'OreilleD': (0, -10 - 12 * S(t * 4, 0.05), 0), 'Queue1': (0, 0, 6 * c)}
    for c_, d in (('G', 0), ('D', 0.5)):
        f = 24 + 4 * S(t, d)
        P['AvHaut' + c_] = (-f - 6, 0, -4.5 * c)
        P['AvBas' + c_] = (2 * f, 0, 0)
        P['AvPied' + c_] = (-f, 0, 0)
        P['ArHaut' + c_] = (-3, 0, -4.5 * c)
    trompe(P, [4, -6, -14, -22], 16 * S(t, -0.15))
    return P
if 'sonne' in bpy.data.actions:
    bpy.data.actions.remove(bpy.data.actions['sonne'])
geste('sonne', 2.4, genoux)
arm.animation_data.action = None
for b in arm.pose.bones:
    b.rotation_euler = (0, 0, 0)
    b.location = (0, 0, 0)

# Jusqu'où va sa tête, devant : de quoi régler « marge_mur_m ».
for nom_ in ('charge', 'sonne'):
    x = bpy.data.actions[nom_]
    arm.animation_data.action = x
    if x.slots:
        arm.animation_data.action_slot = x.slots[0]
    loin, bas = [], []
    for f_ in range(int(x.frame_range[0]), int(x.frame_range[1]) + 1, 3):
        sc.frame_set(f_)
        dg = bpy.context.evaluated_depsgraph_get()
        P_ = [v.co for ob in TOUS for v in ob.evaluated_get(dg).data.vertices]
        loin.append(-min(p_.y for p_ in P_))
        bas.append(min(p_.z for p_ in P_))
    print('AVANCEE', nom_, 'de', round(min(loin), 2), 'a', round(max(loin), 2), 'm ; pieds de', round(min(bas), 2), 'a', round(max(bas), 2))
arm.animation_data.action = None
if os.environ.get('BLEND'):
    bpy.ops.wm.save_as_mainfile(filepath=os.environ['BLEND'])
bpy.ops.export_scene.gltf(filepath=SORTIE, export_format='GLB', export_animation_mode='ACTIONS', export_image_format='WEBP', export_image_quality=90, export_optimize_animation_size=True, export_tangents=False)
print('ECRIT', SORTIE, os.path.getsize(SORTIE))
