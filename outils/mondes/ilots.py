"""ilots.py <sortie.glb> : ce qui est bâti ou posé sur les îlots du Griffon, et les sommets au loin.

À lancer avec Blender 4.5 (module bpy) : murs et dallage des Ruines, branches et plumes du Nid, montagnes.
La roche des îlots vient d'un vrai relevé : ilots_releves.py. Les murs ont la taille exacte de leurs
collisions (ilot.gd). Rouge des sommets : ombre des creux. Repère : celui de Godot, le centre de l'arène vers +X.
"""
import math, os, random, sys
import bpy, bmesh
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

SORTIE = sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.threads_mode, bpy.context.scene.render.threads = 'FIXED', 2
random.seed(8)


def objet(nom, points, faces):
    m = bpy.data.meshes.new(nom)
    m.from_pydata([tuple(p) for p in points], [], [tuple(f) for f in faces])
    m.update()
    o = bpy.data.objects.new(nom, m)
    bpy.context.collection.objects.link(o)
    return o


def seul(o):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def modifier(o, sorte, **reglages):
    seul(o)
    m = o.modifiers.new(sorte, sorte)
    for cle, valeur in reglages.items():
        setattr(m, cle, valeur)
    bpy.ops.object.modifier_apply(modifier=m.name)


def bruit(p, octaves=5):
    return noise.fractal(Vector(p), 1.0, 2.0, octaves)


def ombrer(o, portee=5.0, rayons=40, bas=None):
    """Occlusion : part du ciel vue par chaque sommet, dans le rouge de sa couleur."""
    m = o.data
    arbre = BVHTree.FromPolygons([v.co for v in m.vertices], [p.vertices for p in m.polygons])
    alea = random.Random(1)
    sens = []
    while len(sens) < rayons:
        d = Vector([alea.uniform(-1, 1) for _ in range(3)])
        if 0.1 < d.length < 1:
            sens.append(d.normalized())
    if 'Color' not in m.color_attributes:
        m.color_attributes.new('Color', 'BYTE_COLOR', 'POINT')
    couleurs = m.color_attributes['Color']
    for v in m.vertices:
        n, libre, total = v.normal, 0.0, 0.0
        for d in sens:
            c = d.dot(n)
            if c < 0:
                d, c = -d, -c
            poids = c * (1.0 + 0.6 * d.z)  # le ciel éclaire plus que le vide
            total += poids
            touche = arbre.ray_cast(v.co + n * 0.03, d, portee)
            libre += poids * (1.0 if touche[0] is None else 0.55 * min(touche[3] / portee, 1.0))
        a = (libre / total) ** 1.3 if total else 1.0  # un sommet sans face n'a pas de normale
        couleurs.data[v.index].color_srgb = (a, 1.0, 1.0, 1.0)


def bloc(bm, place, l, h, p, alea, usure=0.05):
    """Une pierre taillée puis usée : arêtes cassées, faces bombées."""
    m = bmesh.new()
    bmesh.ops.create_cube(m, size=1.0)
    bmesh.ops.subdivide_edges(m, edges=m.edges[:], cuts=2, use_grid_fill=True)
    dec = Vector([alea.uniform(-50, 50) for _ in range(3)])
    demi = Vector((l / 2, p / 2, h / 2))
    for v in m.verts:
        c = Vector([v.co[i] * 2 * demi[i] for i in range(3)])
        # Les coins et les arêtes rentrent.
        bords = sum(1 for i in range(3) if abs(v.co[i]) > 0.49)
        if bords >= 2:
            c = c - Vector([math.copysign(usure * (1.6 if bords == 3 else 0.8) * alea.uniform(0.5, 1.5), v.co[i]) if abs(v.co[i]) > 0.49 else 0 for i in range(3)])
        c += Vector([bruit(c * 1.7 + dec, 3) * 0.03 for _ in range(1)] + [0, 0])
        v.co = place @ c
    base = len(bm.verts)
    for v in m.verts:
        bm.verts.new(v.co)
    bm.verts.ensure_lookup_table()
    for f in m.faces:
        bm.faces.new([bm.verts[base + v.index] for v in f.verts])
    m.free()


def murs(R):
    """Les pans de mur : [angle depuis le centre de l'arène, largeur, hauteur], comme dans ilot.gd."""
    bm, alea = bmesh.new(), random.Random(5)
    for angle, large, haut in [(0, 1.9, 6.4), (30, 1.9, 5.4), (-30, 1.9, 5.8), (75, 3.8, 4.8), (-75, 3.8, 5.2), (118, 3.0, 3.2), (-118, 3.0, 3.8)]:
        # Godot : angle vers +Z ; Blender : z devient -y.
        a = -math.radians(angle)
        pied = Matrix.Translation((math.cos(a) * (R - 3.2), math.sin(a) * (R - 3.2), 0)) @ Matrix.Rotation(a + math.pi / 2, 4, 'Z')
        z, rang, appuis = -0.25, 0, []
        while z < haut + 1.1:
            h = alea.uniform(0.42, 0.72)
            if z < haut < z + h + 0.2:
                h = haut - z
            poses = []
            x = -large / 2 - (alea.uniform(0.0, 0.45) if rang % 2 else 0.0)
            while x < large / 2 - 0.12:
                l = alea.uniform(0.55, 1.15)
                g, d = max(x, -large / 2), min(x + l, large / 2)
                if large / 2 - d < 0.3:
                    d = large / 2
                x = d
                # Au-dessus de la collision : quelques pierres qui tiennent encore.
                if z >= haut - 0.01 and (rang_haut(z, haut) > 0 and alea.random() < 0.62 or abs((g + d) / 2 - large * 0.27) > large * 0.3):
                    continue
                if d - g < 0.2:
                    continue
                # Rien ne tient en l'air : il lui faut une pierre dessous, sur les deux tiers de sa longueur.
                if z >= haut - 0.01 and sum(max(min(d, f) - max(g, e), 0) for e, f in appuis) < (d - g) * 0.66:
                    continue
                poses.append((g, d))
                epais = 0.8 + alea.uniform(-0.05, 0.09) + (0.34 if z < 0.2 else 0.0)
                penche = Matrix.Rotation(alea.gauss(0, 0.012), 4, 'Y') @ Matrix.Rotation(alea.gauss(0, 0.02), 4, 'Z')
                bloc(bm, pied @ Matrix.Translation(((g + d) / 2, alea.gauss(0, 0.02), z + h / 2)) @ penche, d - g + 0.02, h + 0.02, epais, alea, 0.04)
            if z < haut - 0.01:
                # Le blocage, derrière le parement : aucun jour entre les pierres.
                bloc(bm, pied @ Matrix.Translation((0, 0, z + h / 2)), large - 0.1, h + 0.04, 0.6, alea, 0.01)
            z += h
            rang += 1
            appuis = poses
        # Des éclats au pied, assez bas pour qu'on marche dessus sans les voir comme un obstacle.
        for _ in range(int(large * 3)):
            t = alea.uniform(0.12, 0.34)
            p = pied @ Matrix.Translation((alea.uniform(-large / 2 - 0.5, large / 2 + 0.5), alea.choice((-1, 1)) * alea.uniform(0.6, 1.7), t * 0.18)) \
                @ Matrix.Rotation(alea.uniform(0, 6), 4, 'Z') @ Matrix.Rotation(alea.uniform(-0.35, 0.35), 4, 'X')
            bloc(bm, p, t * 1.5, t * 0.8, t, alea, 0.03)
    return finir('Murs', bm, 30)


def rang_haut(z, haut):
    return int(z > haut + 0.3)


def dallage(R):
    """Des dalles anciennes, de travers, au ras du sol."""
    bm, alea = bmesh.new(), random.Random(9)
    y = -R
    while y < R:
        p = alea.uniform(0.8, 1.25)
        x = -R + alea.uniform(-0.6, 0)
        while x < R:
            l = alea.uniform(0.8, 1.7)
            c = Vector((x + l / 2, y + p / 2, 0))
            loin = c.length / (R - 3.6) + 0.35 * bruit(c * 0.45, 3)
            if loin < 0.98 and alea.random() > 0.10 + 0.3 * loin ** 3:
                place = Matrix.Translation(c + Vector((0, 0, -0.10 + alea.uniform(-0.012, 0.012)))) @ Matrix.Rotation(alea.gauss(0, 0.05), 4, 'Z') \
                    @ Matrix.Rotation(alea.gauss(0, 0.012), 4, 'X') @ Matrix.Rotation(alea.gauss(0, 0.012), 4, 'Y')
                bloc(bm, place, l - 0.05, 0.27, p - 0.05, alea, 0.045)
            x += l
        y += p
    return finir('Dallage', bm, 30)


def branche(bm, a, b, r, alea, courbe=0.25, cotes=5, pas=5):
    """Une branche tordue de a à b, qui s'amincit."""
    a, b = Vector(a), Vector(b)
    axe = b - a
    u = axe.cross(Vector((0.3, 0.2, 1))).normalized()
    w = axe.cross(u).normalized()
    fu, fw, dec = alea.uniform(-1, 1) * courbe * axe.length, alea.uniform(-0.6, 1) * courbe * axe.length, alea.uniform(0, 99)
    anneaux = []
    for i in range(pas + 1):
        t = i / pas
        c = a + axe * t + (u * fu + w * fw) * math.sin(math.pi * t) + u * bruit((t * 3, dec, 0), 2) * 0.12 * axe.length
        l = r * (1 - 0.72 * t) * (1 + 0.25 * bruit((t * 5, dec, 4), 2))
        anneaux.append([bm.verts.new(c + (u * math.cos(q) + w * math.sin(q)) * l) for q in [2 * math.pi * k / cotes for k in range(cotes)]])
    for i in range(pas):
        for k in range(cotes):
            bm.faces.new((anneaux[i][k], anneaux[i][(k + 1) % cotes], anneaux[i + 1][(k + 1) % cotes], anneaux[i + 1][k]))
    bm.faces.new(anneaux[0][::-1])
    bm.faces.new(anneaux[-1])


def nid(R):
    """Une aire géante : de grosses branches tressées au bord, dont les bouts pendent dans le vide."""
    bm, alea = bmesh.new(), random.Random(3)
    for k in range(230):
        a = 2 * math.pi * k / 230 + alea.uniform(-0.05, 0.05)
        gros = k % 6 == 0
        r0 = R - 1.5 + alea.uniform(-0.75, 1.0)
        tour = alea.choice((-1, 1)) * alea.uniform(0.22, 0.5) * (1.3 if gros else 1.0)
        r1 = R - 1.4 + alea.uniform(-0.6, 1.5)
        z0, z1 = alea.uniform(-0.05, 0.45), alea.uniform(0.0, 0.6)
        # Près du centre, tout reste bas : le combat s'y voit.
        z0, z1 = min(z0, 0.15 + max(r0 - R + 1.8, 0) * 0.4), min(z1, 0.15 + max(r1 - R + 1.8, 0) * 0.4)
        branche(bm, (math.cos(a) * r0, math.sin(a) * r0, z0), (math.cos(a + tour) * r1, math.sin(a + tour) * r1, z1),
                alea.uniform(0.10, 0.17) if gros else alea.uniform(0.03, 0.075), alea, 0.12)
    for k in range(46):
        a = alea.uniform(0, 6.3)
        r = R - alea.uniform(-0.1, 0.9)
        long = alea.uniform(1.6, 4.2)
        branche(bm, (math.cos(a) * r, math.sin(a) * r, alea.uniform(-0.3, 0.2)),
                (math.cos(a + alea.uniform(-0.35, 0.35)) * (r + long * 0.55), math.sin(a + alea.uniform(-0.35, 0.35)) * (r + long * 0.55), -long * alea.uniform(0.35, 1.0)),
                alea.uniform(0.05, 0.14), alea, 0.2)
    # Une litière de brindilles couchées, au ras du sol.
    for k in range(150):
        a, r = alea.uniform(0, 6.3), (R - 2.0) * math.sqrt(alea.uniform(0.05, 1))
        b, l = alea.uniform(0, 6.3), alea.uniform(0.4, 1.3)
        x, y = math.cos(a) * r, math.sin(a) * r
        branche(bm, (x, y, 0.025), (x + math.cos(b) * l, y + math.sin(b) * l, 0.03), alea.uniform(0.012, 0.03), alea, 0.06, 4, 3)
    return finir('Paille', bm, 60)


def plumes(R):
    """De grandes plumes ternes prises dans les branches."""
    bm, alea = bmesh.new(), random.Random(6)
    for k in range(38):
        a = 2 * math.pi * k / 38 + alea.uniform(-0.1, 0.1)
        long, large = alea.uniform(0.8, 1.7), alea.uniform(0.10, 0.17)
        place = Matrix.Translation((math.cos(a) * (R - 1.2), math.sin(a) * (R - 1.2), alea.uniform(0.15, 0.4))) @ Matrix.Rotation(a + alea.uniform(-0.9, 0.9), 4, 'Z') \
            @ Matrix.Rotation(-alea.uniform(0.25, 1.1), 4, 'Y') @ Matrix.Rotation(alea.uniform(-0.5, 0.5), 4, 'X')
        lignes = []
        for i in range(8):
            t = i / 7
            l = large * math.sin(math.pi * min(t * 0.86 + 0.14, 1)) ** 0.7 * (0.12 if t < 0.12 else 1) + 0.006
            creux = -0.35 * t * t * long * 0.4
            lignes.append([bm.verts.new(place @ Vector((t * long, y * l * alea.uniform(0.86, 1.08), creux + (0.03 if y == 0 else 0)))) for y in (-1, 0, 1)])
        for i in range(7):
            for j in range(2):
                bm.faces.new((lignes[i][j], lignes[i + 1][j], lignes[i + 1][j + 1], lignes[i][j + 1]))
    return finir('PlumesPosees', bm, 60)


def finir(nom, bm, angle):
    m = bpy.data.meshes.new(nom)
    bm.to_mesh(m)
    bm.free()
    o = bpy.data.objects.new(nom, m)
    bpy.context.collection.objects.link(o)
    modifier(o, 'TRIANGULATE')
    seul(o)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle))
    ombrer(o, 1.6, 28)
    print(nom, len(o.data.polygons), 'triangles')
    return o


def sommet(nom, graine, large, haut):
    """Une montagne qui perce les nuages : arêtes vives, couloirs."""
    N = 72
    points, faces = [], []
    for j in range(N + 1):
        for i in range(N + 1):
            x, y = (i / N * 2 - 1) * large, (j / N * 2 - 1) * large
            r = math.hypot(x, y) / large
            q = Vector((x / large * 1.6 + graine, y / large * 1.6, graine * 0.7))
            crete, force, s = 0.0, 1.0, 1.0
            for _ in range(5):
                v = 1 - abs(noise.noise(q * s))
                crete += v * v * force
                force *= 0.5
                s *= 2.1
            penche = 0.22 * bruit((x / large + graine, y / large, 2), 2)
            z = haut * (max(1 - r * (1.05 + penche), 0) ** 1.25 * (0.45 + 0.42 * crete) - 0.12 * r)
            points.append((x + 0.05 * large * bruit((x / large * 4, y / large * 4, 7), 2), y, z))
    for j in range(N):
        for i in range(N):
            a = j * (N + 1) + i
            faces.append((a, a + 1, a + N + 2, a + N + 1))
    o = objet(nom, points, faces)
    modifier(o, 'DECIMATE', ratio=0.5)
    modifier(o, 'TRIANGULATE')
    for p in o.data.polygons:
        p.use_smooth = True
    ombrer(o, haut * 0.5, 40)
    print(nom, len(o.data.polygons), 'triangles')
    return o


tout = [
    murs(11.0), dallage(11.0), nid(9.0), plumes(9.0),
    sommet('SommetA', 3.1, 90.0, 120.0), sommet('SommetB', 7.7, 110.0, 105.0),
]
bpy.ops.object.select_all(action='DESELECT')
for o in tout:
    o.data.materials.clear()
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=SORTIE, export_format='GLB', use_selection=True, export_yup=True, export_texcoords=False,
                          export_materials='NONE', export_vertex_color='ACTIVE', export_all_vertex_colors=True)
print(SORTIE, os.path.getsize(SORTIE) // 1024, 'Ko')
