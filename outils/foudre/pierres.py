"""Taille les pierres de la plateforme de foudre : assets/boss_final/foudre/pierres.glb.

Vieille pierre usée : la porte, les deux pylônes, le socle d'une entrée, la plateforme
ronde, une dalle et le mur du grand circuit. Avec Blender en module Python (bpy 5) :

    python3 outils/foudre/pierres.py assets/boss_final/foudre/pierres.glb

Une maille par modèle, légère : une pierre fait 100 à 200 triangles. Pas d'image : la
matière est celle des portails (scripts/boss_final/decor/passage_pierre.gdshader).
  UV : la place sur la bande gravée (x : mètres le long ; y : de 0 à 1 en travers) ;
  y = -9 : pierre sans gravure.
  Couleur du sommet, rouge : un hasard par pierre.
Repère de Blender : -Y devant, Z en haut ; Godot reçoit +Z devant, Y en haut.
"""
import math
import os
import random
import sys

import bpy      # en premier : c'est lui qui apporte bmesh et mathutils
import bmesh
from mathutils import Matrix, Vector, noise

SORTIE = os.path.abspath(sys.argv[-1])
hasard = random.uniform
pierres = []     # (maillage, hasard, bande) ; bande(point) -> UV, ou None


def user(bm, bande=None, usure=0.07, casse=0.12, chanfrein=0.05, coupe=0.5, plat=None):
    """Use une pierre neuve : arêtes émoussées, faces irrégulières, coins cassés.

    coupe : la longueur d'arête visée ; plat : la face tournée vers cette direction reste
    presque plane (on y grave, ou on y marche)."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=chanfrein, segments=1, profile=0.6, affect="EDGES")
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    for _ in range(4):
        longues = [e for e in bm.edges if e.calc_length() > coupe]
        if not longues:
            break
        bmesh.ops.subdivide_edges(bm, edges=longues, cuts=1, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    centre = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
    demi = max((v.co - centre).length for v in bm.verts)
    graine = len(pierres) + 1
    decale = Vector((graine * 7.3, graine * 3.1, graine * 1.7))
    bm.normal_update()
    pas = []
    for s in bm.verts:
        loin = (s.co - centre).length / demi            # 1 aux coins : c'est là que ça casse
        grain = noise.fractal(s.co * 2.3 + decale, 0.8, 2.1, 4)
        coin = max(0.0, noise.noise(s.co * 1.5 + decale * 2) - 0.08) * max(0.0, loin - 0.58) * 3.0
        doux = 0.15 if plat is not None and s.normal.dot(plat) > 0.9 else 1.0
        pas.append(-s.normal * usure * (grain * 0.8 + 0.2) * doux
                   - (s.co - centre).normalized() * coin * casse * 3 * min(1.0, doux + 0.3))
    for s, p in zip(bm.verts, pas):
        s.co += p
    ajouter(bm, bande)


def bloc(coins, bande=None, **options):
    """Une pierre à huit coins."""
    bm = bmesh.new()
    v = [bm.verts.new(c) for c in coins]
    for f in ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
        bm.faces.new([v[i] for i in f])
    user(bm, bande, **options)


def tranche(contour, dessous, dessus, bande=None, **options):
    """Une pierre plate : le même contour de chaque côté. dessous, dessus : (x, y) -> point."""
    bm = bmesh.new()
    bas = [bm.verts.new(dessous(*c)) for c in contour]
    haut = [bm.verts.new(dessus(*c)) for c in contour]
    bm.faces.new(bas)
    bm.faces.new(haut[::-1])
    for i in range(len(contour)):
        k = (i + 1) % len(contour)
        bm.faces.new((bas[i], haut[i], haut[k], bas[k]))
    user(bm, bande, **options)


def ajouter(bm, bande=None):
    maillage = bpy.data.meshes.new("pierre")
    bm.to_mesh(maillage)
    bm.free()
    pierres.append((maillage, random.random(), bande))


def pave(x0, x1, y0, y1, z0, z1, bande=None, penche=0.0, pointe=1.0, **options):
    """Un pavé ; pointe : la largeur du haut, comparée à celle du bas."""
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2
    coins = []
    for y in (y0, y1):
        for x, z in ((x0, z0), (x1, z0), (x1, z1), (x0, z1)):
            serre = pointe if z == z1 else 1.0
            coins.append(Vector((mx + (x - mx) * serre, my + (y - my) * serre, z)))
    centre = sum(coins, Vector()) / 8
    axe = Vector((random.gauss(0, 1), random.gauss(0, 1), random.gauss(0, 1))).normalized()
    tour = Matrix.Rotation(penche, 3, axe)
    bloc([tour @ (c - centre) + centre for c in coins], bande, **options)


def secteur(r0, r1, a0, a1, z0, z1, **options):
    """Une pierre de pavage, entre deux rayons et deux angles."""
    def arc(r, depuis, vers):
        n = max(1, round(r * abs(vers - depuis) / .7))
        return [(r * math.cos(depuis + (vers - depuis) * k / n), r * math.sin(depuis + (vers - depuis) * k / n)) for k in range(n + 1)]
    tranche(arc(r1, a0, a1) + (arc(r0, a1, a0) if r0 > .1 else [(0, 0)]),
            lambda x, y: Vector((x, y, z0)), lambda x, y: Vector((x, y, z1)), **options)


def eclat(centre, taille):
    """Un éclat de roche : une forme pleine à facettes, jamais un cube."""
    bm = bmesh.new()
    forme = (hasard(.7, 1.3), hasard(.5, .9), hasard(.45, .85))
    for _ in range(12):
        q = Vector((random.gauss(0, 1), random.gauss(0, 1), random.gauss(0, 1))).normalized() * hasard(.75, 1.1)
        bm.verts.new([q[k] * forme[k] * taille for k in range(3)])
    creux = bmesh.ops.convex_hull(bm, input=bm.verts[:])
    dedans = [v for v in set(creux["geom_interior"] + creux["geom_unused"]) if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.delete(bm, geom=dedans, context="VERTS")
    for v in bm.verts:
        v.co += centre
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ajouter(bm)


def en_hauteur(x, large, depuis=0.0):
    """Une bande gravée debout, centrée sur x."""
    return lambda p: (p.z + depuis, (p.x - x) / large + 0.5)


def en_travers(z, haut, depuis=0.0):
    """Une bande gravée couchée, centrée sur la hauteur z."""
    return lambda p: (p.x + 20.0 + depuis, (p.z - z) / haut + 0.5)


DEVANT = Vector((0, -1, 0))
DESSUS = Vector((0, 0, 1))


# --- Les modèles ------------------------------------------------------------------------

def porte():
    """Deux piles, un linteau en pierres taillées, et la stèle où se grave le signe.

    Le passage : 6,4 m sur 3,1. La stèle : 3,7 m de large, de 4 à 8,5 m de haut ; sa face
    est à 0,36 m devant le milieu."""
    for cote in (-1, 1):
        def x(a, b):
            return sorted((cote * a, cote * b))
        pave(*x(3.06, 4.95), -.88, .88, -.05, .4)
        z = .4
        for i, h in enumerate((.95, .72, 1.03)):
            avance = hasard(0, .06)
            pave(*x(3.2 + hasard(0, .05), 4.62 + hasard(-.1, .1)), -.58 - avance, .58 + avance, z + .006, z + h - .006,
                 en_hauteur(cote * 3.9, .9, i * 1.7), hasard(-.02, .02), plat=DEVANT)
            z += h
        # L'épaule, contre la stèle, et des pierres tombées au pied.
        pave(*x(1.92, 2.95), -.44, .44, 4.02, 4.95 + .25 * cote, penche=.05 * cote, casse=.3)
        pave(*x(3.05, 4.1), -.42, .42, 4.02, 4.5 - .12 * cote, penche=-.04 * cote, casse=.3)
        for _ in range(5):
            eclat(Vector((cote * hasard(4.6, 5.6), hasard(-.9, .7), hasard(0, .1))), hasard(.12, .36))
    bords = [-4.95, -3.05, -1.2, 1.2, 3.05, 4.95]
    for i in range(5):
        clef = i == 2
        pave(bords[i] + .01, bords[i + 1] - .01, -.68 - .08 * clef, .68 + .08 * clef, 3.05 if clef else 3.12, 4.0 + .06 * clef + hasard(-.03, .03),
             en_travers(3.55, .8), hasard(-.012, .012), plat=DEVANT)
    # La stèle : un seul bloc dressé, le haut usé en ogive, un coin parti en éclats.
    contour = [(-1.85, 4.02), (1.85, 4.02), (1.82, 5.4), (1.86, 6.6), (1.62, 7.2), (1.2, 7.5), (1.05, 7.95), (.5, 8.38),
               (-.1, 8.52), (-.75, 8.4), (-1.3, 8.05), (-1.68, 7.5), (-1.84, 6.8), (-1.8, 5.4)]
    tranche(contour, lambda x, z: Vector((x, -.36, z)), lambda x, z: Vector((x, .36, z)), plat=DEVANT, usure=.08)
    for _ in range(11):
        eclat(Vector((hasard(1.35, 2.7), hasard(-.4, .4), hasard(7.1, 8.9))), hasard(.06, .26))


def pylone():
    """Trois pierres dressées, de plus en plus étroites ; 3,1 m. Le signe flotte au-dessus."""
    pave(-.62, .62, -.62, .62, -.05, .34, usure=.05)
    pave(-.47, .47, -.47, .47, .34, .62, usure=.03)
    pave(-.4, .4, -.4, .4, .62, 1.78, en_hauteur(0, .7), .012, .88, usure=.035, coupe=.6, plat=DEVANT)
    pave(-.345, .345, -.345, .345, 1.79, 2.72, en_hauteur(0, .7, .4), -.02, .84, usure=.035, coupe=.6, plat=DEVANT)
    pave(-.36, .36, -.36, .36, 2.73, 2.93, usure=.025)
    for _ in range(4):
        a = hasard(0, math.tau)
        eclat(Vector((.75 * math.cos(a), .75 * math.sin(a), .03)), hasard(.08, .18))


def griffes(rayon, bas, haut):
    """Quatre crocs de vieux fer, qui serrent la charge."""
    for i in range(4):
        a = i * math.pi / 2 + math.pi / 4
        bm = bmesh.new()
        anneaux = []
        for k in range(6):
            t = k / 5
            r = rayon * (1.0 + .55 * math.sin(t * math.pi) - .30 * t)
            gros = .085 * (1 - .82 * t)
            centre = Vector((r * math.cos(a), r * math.sin(a), bas + (haut - bas) * t))
            dehors, cote = Vector((math.cos(a), math.sin(a), .4 - t)).normalized(), Vector((-math.sin(a), math.cos(a), 0))
            anneaux.append([bm.verts.new(centre + dehors * gros * math.cos(b) + cote * gros * .8 * math.sin(b))
                            for b in (0, math.pi / 2, math.pi, 3 * math.pi / 2)])
        for un, deux in zip(anneaux, anneaux[1:]):
            for j in range(4):
                bm.faces.new((un[j], un[(j + 1) % 4], deux[(j + 1) % 4], deux[j]))
        bm.faces.new(anneaux[-1])
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        ajouter(bm)


def borne():
    """Le petit pylône du labyrinthe : 1,3 m, sur lequel on ne bute pas."""
    pave(-.26, .26, -.26, .26, -.03, .16, usure=.025, chanfrein=.025)
    pave(-.18, .18, -.18, .18, .16, 1.2, en_hauteur(0, .34), .02, .74, usure=.02, casse=.14, chanfrein=.025, coupe=.45, plat=DEVANT)


def socle():
    """Une entrée au sol : un rond de pierre de 1,1 m de rayon, presque à plat."""
    for i in range(8):
        a = i * math.tau / 8
        secteur(.62, 1.1, a + .02, a + math.tau / 8 - .02, -.12, .085, usure=.02, casse=.12, chanfrein=.02, plat=DESSUS)
    for i in range(4):
        a = i * math.tau / 4 + .3
        secteur(0, .58, a + .03, a + math.tau / 4 - .03, -.12, .05, usure=.015, casse=.05, chanfrein=.015, plat=DESSUS)


def plateforme():
    """Un rond de pavés de 8,5 m de rayon, posé sur un rocher arraché."""
    for r0, r1, combien, tourne in ((0, 1.9, 5, .2), (1.93, 3.9, 9, .0), (3.93, 6.1, 15, .13), (6.13, 8.45, 21, .05)):
        for i in range(combien):
            a, pas = i * math.tau / combien + tourne, math.tau / combien
            joint = .02 / r1
            bord = r1 + (hasard(-.12, .16) if r1 > 8 else 0)
            secteur(r0, bord, a + joint, a + pas - joint, -.75 - hasard(0, .5) * (r1 > 8), -.004, usure=.09,
                    casse=.16 if r1 > 8 else .03, chanfrein=.035, coupe=1.1, plat=DESSUS)
    # Le rocher : un cône tout bosselé, la pointe en bas.
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=False, segments=22, radius1=.25, radius2=7.9, depth=8.0)
    bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > 3], cuts=5, use_grid_fill=True)
    for s in bm.verts:
        s.co.z -= 4.55
        bas = (-.55 - s.co.z) / 8.0
        s.co.x *= 1 - .35 * math.sin(bas * math.pi)
        s.co.y *= 1 - .35 * math.sin(bas * math.pi)
        bosse = noise.fractal(s.co * .45 + Vector((3, 8, 1)), .8, 2.2, 4)
        s.co += Vector((s.co.x, s.co.y, 0)).normalized() * bosse * 1.5 * min(1, bas * 4) + Vector((0, 0, bosse * .9 * min(1, bas * 3)))
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ajouter(bm)


def dalle(cote, epais):
    pave(-cote / 2, cote / 2, -cote / 2, cote / 2, -epais, 0, usure=.09, chanfrein=.05, coupe=1.2, plat=DESSUS)


def mur():
    """Le fond du grand circuit : trois étages de grosses pierres, de plus en plus étroits.

    Un étage fait 4,6 m de haut et porte 3, 2, puis 1 porte tous les 4,6 m ; le premier
    est au ras du sol, le milieu de ses portes à 3,6 m. Sa face est à 0,2 m devant."""
    bas = 0.0
    for rangee, (haut, large) in enumerate(((5.9, 15.0), (10.5, 10.4), (16.4, 5.8))):
        assises = round((haut - bas) / 1.16)
        h = (haut - bas) / assises
        for k in range(assises):
            z = bas + k * h
            retrait = hasard(0, .28)
            nombre = max(2, round((large - 2 * retrait) / 2.5))
            bords = [-large / 2 + retrait + i * (large - 2 * retrait) / nombre for i in range(nombre + 1)]
            for i in range(1, nombre):
                bords[i] += hasard(-.35, .35)
            for i in range(nombre):
                dernier = rangee == 2 and k == assises - 1
                pave(bords[i] + .012, bords[i + 1] - .012, -.2 - hasard(0, .025), .6 + hasard(0, .1), z + .012, z + h - .012,
                     penche=hasard(-.008, .008), casse=.3 if dernier else .12, coupe=.9, plat=DEVANT)
        bas = haut
    for _ in range(14):
        eclat(Vector((random.choice((-1, 1)) * hasard(5.2, 8.6), hasard(-.7, .7), hasard(0, .15) if random.random() < .6 else hasard(6, 14))),
              hasard(.12, .5))


# --- Réunir et enregistrer ----------------------------------------------------------------

def reunir(nom, modele, *mesures):
    pierres.clear()
    random.seed(nom)
    modele(*mesures)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    couleur = bm.loops.layers.float_color.new("Color")
    for maillage, numero, bande in pierres:
        debut = len(bm.faces)
        bm.from_mesh(maillage)
        bm.faces.ensure_lookup_table()
        for face in bm.faces[debut:]:
            for coin in face.loops:
                coin[uv].uv = bande(coin.vert.co) if bande else (0, -9)
                coin[couleur] = (numero, 0, 0, 1)
    maillage = bpy.data.meshes.new(nom)
    bm.to_mesh(maillage)
    for p in maillage.polygons:
        p.use_smooth = True
    maillage.set_sharp_from_angle(angle=math.radians(34))
    objet = bpy.data.objects.new(nom, maillage)
    bpy.context.collection.objects.link(objet)
    objet.select_set(True)
    print(f"{nom} : {len(maillage.polygons)} triangles, {len(pierres)} pierres")


bpy.ops.wm.read_factory_settings(use_empty=True)
reunir("Porte", porte)
reunir("Pylone", pylone)
reunir("Griffes", griffes, .5, 2.86, 4.5)
reunir("Borne", borne)
reunir("Socle", socle)
reunir("Plateforme", plateforme)
reunir("Dalle3", dalle, 2.9, .4)
reunir("Dalle4", dalle, 3.92, .5)
reunir("Mur", mur)
bpy.ops.export_scene.gltf(filepath=SORTIE, export_format="GLB", use_selection=True, export_vertex_color="ACTIVE",
                          export_all_vertex_colors=True, export_materials="NONE")
