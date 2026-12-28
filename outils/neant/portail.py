"""Taille les pierres du portail du Néant : assets/boss_final/neant/portail.glb.

Une arche en ruine : deux piles, neuf claveaux dont un qui flotte, un seuil, des éclats.
Le passage fait 3,6 m sur 5. Avec Blender en module Python (bpy 5) :

    python3 outils/neant/portail.py assets/boss_final/neant/portail.glb
    python3 outils/neant/portail.py assets/boss_final/neant/portail_loin.glb 0.07     (vu de loin)

Le modèle n'a pas d'image : la matière est scripts/boss_final/decor/passage_pierre.gdshader.
  UV : la place sur la bande gravée (x : mètres le long du passage ; y : 0 dedans, 1
  dehors) ; y = -9 : pierre sans gravure.
  Couleur du sommet, rouge : un hasard par pierre.
"""
import math
import os
import random
import sys

import bpy      # en premier : c'est lui qui apporte bmesh et mathutils
import bmesh
from mathutils import Matrix, Vector, noise

SORTIE = os.path.abspath(sys.argv[1])
LARGEUR, HAUTEUR = 3.6, 5.0
DEMI = LARGEUR / 2
NAISSANCE = HAUTEUR - DEMI      # là où l'arc commence
EPAISSEUR = 0.55                # la moitié
BANDE = 0.82                    # largeur des pierres autour du passage
CLAVEAUX = 9
GARDE = float(sys.argv[2]) if len(sys.argv) > 2 else 0.34      # part des triangles gardés
random.seed(5)
hasard = random.uniform
pierres = []                    # (maillage, hasard, gravée)


def ajouter(maillage, gravee=False):
    pierres.append((maillage, random.random(), gravee))


def tourne(angle, axe=None):
    axe = axe or Vector((random.gauss(0, 1), random.gauss(0, 1), random.gauss(0, 1))).normalized()
    return Matrix.Rotation(angle, 3, axe)


def bloc(coins, usure=0.045, casse=0.10):
    """Une pierre à huit coins : arêtes émoussées, faces irrégulières, coins cassés."""
    bm = bmesh.new()
    v = [bm.verts.new(c) for c in coins]
    for f in ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
        bm.faces.new([v[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.035, segments=2, profile=0.6, affect="EDGES")
    for _ in range(4):
        longues = [e for e in bm.edges if e.calc_length() > 0.15]
        if not longues:
            break
        bmesh.ops.subdivide_edges(bm, edges=longues, cuts=1, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    centre = sum(coins, Vector()) / 8
    demi = max((c - centre).length for c in coins)
    graine = len(pierres) + 1
    decale = Vector((graine * 7.3, graine * 3.1, graine * 1.7))
    bm.normal_update()
    pas = []
    for s in bm.verts:
        loin = (s.co - centre).length / demi            # 1 aux coins : c'est là que ça casse
        grain = noise.fractal(s.co * 2.6 + decale, 0.9, 2.1, 4)
        coin = max(0.0, noise.noise(s.co * 1.7 + decale * 2) - 0.12) * max(0.0, loin - 0.62) * 3.2
        pas.append(-s.normal * usure * (grain * 0.6 + 0.2) - (s.co - centre).normalized() * coin * casse * 3)
    for s, p in zip(bm.verts, pas):
        s.co += p
    return alleger(rendre(bm))


def alleger(maillage):
    """Garde la forme avec moins de triangles : la matière porte déjà le grain de la pierre."""
    objet = bpy.data.objects.new("pierre", maillage)
    bpy.context.collection.objects.link(objet)
    objet.modifiers.new("Alleger", "DECIMATE").ratio = GARDE
    leger = bpy.data.meshes.new_from_object(objet.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(objet)
    return leger


def rendre(bm):
    maillage = bpy.data.meshes.new("pierre")
    bm.to_mesh(maillage)
    bm.free()
    return maillage


def pave(x0, x1, y0, y1, z0, z1, angle=0.0, **options):
    coins = [Vector(c) for c in ((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1),
                                 (x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1))]
    centre = sum(coins, Vector()) / 8
    rotation = tourne(angle, Vector((0, 0, 1)))
    return bloc([rotation @ (c - centre) + centre for c in coins], **options)


def claveau(i, rayon, epaisseur, ecart=(0, 0, 0), angle=0.0):
    joint = 0.012 / DEMI
    a0, a1 = math.pi * i / CLAVEAUX + joint, math.pi * (i + 1) / CLAVEAUX - joint
    coins = [Vector((r * math.cos(a), y, NAISSANCE + r * math.sin(a)))
             for y in (-epaisseur, epaisseur) for r, a in ((DEMI, a0), (rayon, a0), (rayon, a1), (DEMI, a1))]
    centre = sum(coins, Vector()) / 8
    rotation = tourne(angle)
    return bloc([rotation @ (c - centre) + centre + Vector(ecart) for c in coins])


def eclat(centre, taille):
    """Un éclat de roche : une forme pleine à facettes, jamais un cube."""
    bm = bmesh.new()
    forme = (hasard(.7, 1.3), hasard(.5, .9), hasard(.45, .85))
    for _ in range(13):
        q = Vector((random.gauss(0, 1), random.gauss(0, 1), random.gauss(0, 1))).normalized() * hasard(.75, 1.1)
        bm.verts.new([q[k] * forme[k] for k in range(3)])
    creux = bmesh.ops.convex_hull(bm, input=bm.verts[:])
    dedans = [v for v in set(creux["geom_interior"] + creux["geom_unused"]) if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.delete(bm, geom=dedans, context="VERTS")
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=.06, segments=1, affect="EDGES")
    rotation = tourne(hasard(0, math.tau))
    for v in bm.verts:
        v.co = centre + rotation @ (v.co * taille)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return rendre(bm)


def tailler():
    for cote in (-1, 1):
        def large(a, b):
            return sorted((cote * a, cote * b))
        x = large(DEMI - .14, DEMI + BANDE + .30)
        ajouter(pave(*x, -EPAISSEUR - .30, EPAISSEUR + .30, 0.0, .34))                    # le socle
        hauteurs = [0.78, 0.62, 0.86, 0.6]
        part = (NAISSANCE - 0.34 - 0.2) / sum(hauteurs)
        z = 0.34
        for h in hauteurs:
            jeu, avance = hasard(-.03, .03), hasard(0, .05)
            x = large(DEMI + .02 + jeu * .5, DEMI + BANDE + jeu)
            ajouter(pave(*x, -EPAISSEUR - avance, EPAISSEUR + avance, z + .008, z + h * part - .008, hasard(-.02, .02)), True)
            z += h * part
        x = large(DEMI - .10, DEMI + BANDE + .16)
        ajouter(pave(*x, -EPAISSEUR - .14, EPAISSEUR + .14, NAISSANCE - .2, NAISSANCE, usure=.03))    # l'imposte
    # Le septième claveau est parti ; ses voisins ont bougé.
    bouge = {5: ((-.03, .02, .03), .05), 6: ((-.55, .1, .62), .42), 7: ((-.05, -.03, .02), -.06)}
    for i in range(CLAVEAUX):
        clef = i == CLAVEAUX // 2
        ecart, angle = bouge.get(i, ((0, 0, 0), hasard(-.015, .015)))
        rayon = DEMI + BANDE + (.22 if clef else hasard(-.03, .05))
        ajouter(claveau(i, rayon, EPAISSEUR + (.10 if clef else hasard(-.02, .03)), ecart, angle), True)
    for _ in range(12):
        a, r = math.pi * hasard(6, 7) / CLAVEAUX, DEMI + BANDE + hasard(.2, 1.3)
        ajouter(eclat(Vector((r * math.cos(a) + hasard(-.3, .3), hasard(-.5, .5), NAISSANCE + r * math.sin(a))), hasard(.06, .17)))
    for x0, x1 in ((-2.2, -.7), (-.7, .65), (.65, 2.2)):
        ajouter(pave(x0 + .01, x1 - .01, -1.25, 1.25, -.16, .05, hasard(-.015, .015)))     # le seuil


def bande(p):
    """La place d'un point sur la bande gravée, d'un pied de l'arche à l'autre."""
    if p.z < NAISSANCE:
        tour = p.z if p.x > 0 else 2 * NAISSANCE + math.pi * (DEMI + BANDE / 2) - p.z
        return tour, (abs(p.x) - DEMI) / BANDE
    angle = math.atan2(p.z - NAISSANCE, p.x)
    return NAISSANCE + angle * (DEMI + BANDE / 2), (math.hypot(p.x, p.z - NAISSANCE) - DEMI) / BANDE


def reunir():
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    couleur = bm.loops.layers.float_color.new("Color")
    for maillage, numero, gravee in pierres:
        debut = len(bm.faces)
        bm.from_mesh(maillage)
        bm.faces.ensure_lookup_table()
        for face in bm.faces[debut:]:
            for coin in face.loops:
                coin[uv].uv = bande(coin.vert.co) if gravee else (0, -9)
                coin[couleur] = (numero, 0, 0, 1)
    maillage = bpy.data.meshes.new("Portail")
    bm.to_mesh(maillage)
    for p in maillage.polygons:
        p.use_smooth = True
    maillage.set_sharp_from_angle(angle=math.radians(38))
    objet = bpy.data.objects.new("Portail", maillage)
    bpy.context.collection.objects.link(objet)
    return objet


bpy.ops.wm.read_factory_settings(use_empty=True)
tailler()
portail = reunir()
portail.select_set(True)
bpy.context.view_layer.objects.active = portail
bpy.ops.export_scene.gltf(filepath=SORTIE, export_format="GLB", use_selection=True, export_vertex_color="ACTIVE",
                          export_all_vertex_colors=True, export_materials="NONE")
print(f"{SORTIE} : {len(portail.data.polygons)} triangles, {len(pierres)} pierres")
