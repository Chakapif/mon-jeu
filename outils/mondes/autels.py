"""autels.py <sortie.glb> : l'autel commun des esprits et celui de l'air.

À lancer avec Blender 4.5 (module bpy). De la vieille pierre taillée à huit pans, usée, ébréchée, avec une
vasque et des signes gravés. Les tailles sont celles des collisions (ossature/autel.gd : rayon 0,8 à 1 m,
hauteur 1,2 m ; air/autel_air.gd : fût de 0,55 m, table à 1,5 m). Couleur des sommets : rouge = ombre des
creux, bleu à 0 = gravé (roche.gdshader y met la lueur de l'élément).
"""
import math, os, random, sys
import bpy, bmesh
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from controle_signes import verifier
from motifs_graves import ASTRE, COMETE, LAC, LUNE, MAREE, RIDES, SPIRALE, VIEILLE_PORTE, VIEUX_CADRE

SORTIE = sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.threads_mode, bpy.context.scene.render.threads = 'FIXED', 2


def bruit(p, octaves=4):
    return noise.fractal(Vector(p), 1.0, 2.0, octaves)


def tour(bm, profil, pans, C=96, rond=0.35):
    """Un volume tourné : [rayon, hauteur], à « pans » côtés adoucis."""
    lignes = []
    for r, z in profil:
        ligne = []
        for i in range(C):
            a = 2 * math.pi * i / C
            k = math.pi / pans
            pan = math.cos(k) / math.cos((a % (2 * k)) - k)
            ligne.append(bm.verts.new((math.cos(a) * r * (pan * (1 - rond) + rond), math.sin(a) * r * (pan * (1 - rond) + rond), z)))
        lignes.append(ligne)
    for j in range(len(lignes) - 1):
        for i in range(C):
            bm.faces.new((lignes[j][i], lignes[j][(i + 1) % C], lignes[j + 1][(i + 1) % C], lignes[j + 1][i]))
    bm.faces.new(lignes[0][::-1])
    bm.faces.new(lignes[-1])


def serrer(profil, pas=0.05):
    """Ajoute des points le long du profil, pour que l'usure ait de quoi mordre."""
    sortie = [profil[0]]
    for a, b in zip(profil, profil[1:]):
        n = max(1, round(math.hypot(b[0] - a[0], b[1] - a[1]) / pas))
        sortie += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(1, n + 1)]
    return sortie


def user(bm, graine, eclats, force=1.0):
    """Le temps : la pierre ondule, s'écaille, et des coins ont sauté."""
    alea = random.Random(graine)
    coups = []
    haut = max(v.co.z for v in bm.verts)
    for _ in range(eclats):
        a, z = alea.uniform(0, 6.3), alea.choice((0.02, haut * 0.97, haut, haut * alea.uniform(0.2, 0.9)))
        proches = max((v for v in bm.verts if abs(v.co.z - z) < 0.09), key=lambda v: v.co.x * math.cos(a) + v.co.y * math.sin(a))
        n = Vector((math.cos(a), math.sin(a), alea.uniform(0.2, 1.1) if z > haut * 0.5 else -0.4)).normalized()
        coups.append((n, z, proches.co.dot(n) - alea.uniform(0.02, 0.065)))
    bm.normal_update()
    normales = {v: v.normal.copy() for v in bm.verts}
    for v in bm.verts:
        p = v.co
        for n, z, d in coups:
            depasse = p.dot(n) - d
            if depasse > 0 and abs(p.z - z) < 0.2:  # un éclat reste un éclat
                p -= n * depasse * 0.96
        c = Vector((graine, 0, 0))
        v.co = p + normales[v] * force * (0.018 * bruit(p * 2.3 + c) + 0.007 * bruit(p * 9 + c) - 0.012 * max(bruit(p * 4.5 + c * 2, 3), 0) ** 2 * 4)


def graver(bm, rayon, z0, z1, motifs, large=0.024):
    """Un motif par pan, en creux sombre à fleur de pierre."""
    verifier({f"pan {i + 1}": m for i, m in enumerate(motifs)}, "autels.py, ")
    pans = len(motifs)
    marque = bm.loops.layers.float_color['grave']
    for f in bm.faces:  # une couleur neuve est blanche : rien n'est encore gravé
        for b in f.loops:
            b[marque] = (0, 0, 0, 1)
    for k in range(pans):
        a = 2 * math.pi * (k + 0.5) / pans
        n = Vector((math.cos(a), math.sin(a), 0))
        u = Vector((-math.sin(a), math.cos(a), 0))
        traits = [((x0 * 0.5, (y0 + 1) / 2), (x1 * 0.5, (y1 + 1) / 2))
                  for ligne in motifs[k] for (x0, y0), (x1, y1) in zip(ligne, ligne[1:])]
        h = z1 - z0
        for (x0, y0), (x1, y1) in traits:
            p, q = [n * rayon + u * x * h * 0.6 + Vector((0, 0, z0 + y * h)) for x, y in ((x0, y0), (x1, y1))]
            l = (q - p).normalized().cross(n) * large / 2
            # Assez de points pour épouser la pierre bosselée.
            pas = max(2, round((q - p).length / 0.035))
            bords = [[bm.verts.new(p.lerp(q, k / pas) + l * cote * (1 - 0.3 * k / pas)) for cote in (-1, 1)] for k in range(pas + 1)]
            for (a0, a1), (b0, b1) in zip(bords, bords[1:]):
                f = bm.faces.new((a0, a1, b1, b0))
                f.normal_update()
                if f.normal.dot(n) < 0:
                    f.normal_flip()
                for b in f.loops:
                    b[marque] = (1, 1, 1, 1)


def poser(nom, bm):
    """Colle les gravures à la pierre, calcule l'ombre des creux, et range l'objet."""
    marque = bm.loops.layers.float_color['grave']
    pierre = [f for f in bm.faces if f.loops[0][marque][0] < 0.5]
    arbre = BVHTree.FromPolygons([v.co for v in bm.verts], [[v.index for v in f.verts] for f in pierre])
    for f in bm.faces:
        if f.loops[0][marque][0] > 0.5:
            for v in f.verts:
                ou, n, _, _ = arbre.find_nearest(v.co)
                v.co = ou + n * 0.008
    m = bpy.data.meshes.new(nom)
    bm.to_mesh(m)
    o = bpy.data.objects.new(nom, m)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(34))
    grave = [d.color[0] for d in m.color_attributes['grave'].data]
    m.color_attributes.remove(m.color_attributes['grave'])
    c = m.color_attributes.new('Color', 'BYTE_COLOR', 'CORNER')
    alea, sens = random.Random(1), []
    while len(sens) < 48:
        d = Vector([alea.uniform(-1, 1) for _ in range(3)])
        if 0.1 < d.length < 1:
            sens.append(d.normalized())
    ombre = []
    for v in m.vertices:
        libre = total = 0.0
        for d in sens:
            k = d.dot(v.normal)
            if k < 0:
                d, k = -d, -k
            k *= 1 + 0.7 * d.z
            total += k
            t = arbre.ray_cast(v.co + v.normal * 0.012, d, 0.9)
            sol = d.z < 0 and v.co.z + d.z * 0.9 < 0
            libre += k * (0.35 if sol else 1.0 if t[0] is None else 0.4 * t[3] / 0.9)
        ombre.append((libre / total) ** 1.4 if total else 1.0)
    for i, b in enumerate(m.loops):
        c.data[i].color_srgb = (0.05 if grave[i] > 0.5 else ombre[b.vertex_index], 1.0, 0.0 if grave[i] > 0.5 else 1.0, 1.0)
    m.color_attributes.active_color = c
    o.select_set(False)
    print(nom, sum(len(p.vertices) - 2 for p in m.polygons), 'triangles')
    return o


def morceaux(bm, r, nombre, graine):
    """Des éclats tombés au pied."""
    alea = random.Random(graine)
    for _ in range(nombre):
        a, t = alea.uniform(0, 6.3), alea.uniform(0.05, 0.13)
        m = bmesh.new()
        bmesh.ops.create_icosphere(m, subdivisions=2, radius=t)
        for v in m.verts:
            v.co *= 1 + 0.5 * bruit(v.co * 9 + Vector((a * 9, 0, 0)), 3)
            v.co.z *= 0.6
        place = Matrix.Translation((math.cos(a) * (r + alea.uniform(0, 0.25)), math.sin(a) * (r + alea.uniform(0, 0.25)), t * 0.3)) @ Matrix.Rotation(alea.uniform(0, 6), 4, 'Z')
        base = [bm.verts.new(place @ v.co) for v in m.verts]
        for f in m.faces:
            bm.faces.new([base[v.index] for v in f.verts])
        m.free()


bm = bmesh.new()
bm.loops.layers.float_color.new('grave')
tour(bm, serrer([(1.0, 0.0), (1.0, 0.17), (0.93, 0.22), (0.84, 0.25), (0.80, 0.30), (0.76, 0.80), (0.80, 0.86), (0.90, 0.92), (0.92, 1.0),
                 (0.92, 1.17), (0.86, 1.2), (0.66, 1.2), (0.60, 1.17), (0.52, 1.05), (0.34, 0.98), (0.02, 0.96)]), 8)
user(bm, 3, 11)
morceaux(bm, 0.98, 7, 4)
bm.verts.index_update()
graver(bm, 0.8, 0.37, 0.70, [MAREE, COMETE, VIEILLE_PORTE, RIDES, LAC, ASTRE, VIEUX_CADRE, LUNE])
bm.verts.index_update()
commun = poser('AutelCommun', bm)

bm = bmesh.new()
bm.loops.layers.float_color.new('grave')
tour(bm, serrer([(1.3, 0.0), (1.3, 0.14), (1.26, 0.17), (1.02, 0.17), (0.98, 0.20), (0.96, 0.32), (0.62, 0.34), (0.55, 0.40), (0.50, 0.85),
                 (0.52, 1.22), (0.60, 1.30), (0.78, 1.36), (0.80, 1.42), (0.80, 1.5), (0.74, 1.53), (0.56, 1.53), (0.50, 1.49), (0.36, 1.42), (0.02, 1.39)]), 6, rond=0.5)
user(bm, 8, 9)
morceaux(bm, 1.15, 6, 9)
bm.verts.index_update()
graver(bm, 0.53, 0.50, 1.08, [RIDES, LUNE, VIEILLE_PORTE, SPIRALE, LAC, COMETE])
bm.verts.index_update()
air = poser('AutelAir', bm)

for o in (commun, air):
    o.data.materials.clear()
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=SORTIE, export_format='GLB', use_selection=True, export_yup=True, export_texcoords=False,
                          export_materials='NONE', export_vertex_color='ACTIVE', export_all_vertex_colors=True)
print(SORTIE, os.path.getsize(SORTIE) // 1024, 'Ko')
