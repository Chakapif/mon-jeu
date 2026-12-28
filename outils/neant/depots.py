"""Ce que chaque esprit a laissé sur son arche : assets/boss_final/neant/depot_<element>.glb.

  air : de grandes plumes plantées dans les joints    eau : des glaçons sous les corniches
  feu : des braises presque éteintes au pied          terre : du sable amassé contre les piles
  foudre : des éclats de roche vitrifiée, là où elle est tombée

Mêmes mesures que portail.py. Avec Blender en module Python (bpy 5) :

    python3 outils/neant/depots.py assets/boss_final/neant

Matière : scripts/boss_final/decor/arche_depot.gdshader.
  Couleur du sommet : rouge, un hasard par morceau ; vert, 0 au pied du morceau, 1 au bout.
  UV, pour les plumes : x en travers (0 à 1), y le long.
"""
import math
import os
import random
import sys

import bpy      # en premier : c'est lui qui apporte bmesh et mathutils
import bmesh
from mathutils import Matrix, Vector, noise

SORTIE = os.path.abspath(sys.argv[1])
hasard = random.uniform
HAUT = Vector((0, 0, 1))
DEDANS, DEHORS = 1.82, 2.62     # une pile, en largeur
FACE = 0.57                     # sa face avant ou arrière


class Tas:
    """Tous les morceaux d'un élément, dans un seul maillage."""

    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.couleur = self.bm.loops.layers.float_color.new("Color")

    def ajouter(self, points, faces, bouts, uvs=None):
        numero = random.random()
        v = [self.bm.verts.new(p) for p in points]
        for f in faces:
            face = self.bm.faces.new([v[i] for i in f])
            for coin, i in zip(face.loops, f):
                coin[self.couleur] = (numero, bouts[i], 0, 1)
                coin[self.uv].uv = uvs[i] if uvs else (0, 0)

    def pointe(self, pied, vers, longueur, rayon, cotes=6, etages=4, bosse=0.25, bout=0.0, pointu=1.0):
        """Un cône irrégulier : glaçon ou éclat."""
        vers = vers.normalized()
        a = vers.orthogonal().normalized()
        b = vers.cross(a)
        points, bouts, faces = [], [], []
        larges = [hasard(1 - bosse, 1 + bosse) for _ in range(cotes)]
        for e in range(etages):
            t = e / etages
            r = rayon * ((1 - t) ** pointu * (1 - bout) + bout) * hasard(1 - bosse * .4, 1 + bosse * .4)
            for k in range(cotes):
                w = math.tau * k / cotes
                points.append(pied + vers * longueur * t + (a * math.cos(w) + b * math.sin(w)) * r * larges[k])
                bouts.append(t)
        points.append(pied + vers * longueur + (a * hasard(-1, 1) + b * hasard(-1, 1)) * rayon * .3)
        bouts.append(1.0)
        for e in range(etages - 1):
            for k in range(cotes):
                i, j = e * cotes + k, e * cotes + (k + 1) % cotes
                faces.append((i, j, j + cotes, i + cotes))
        dernier = (etages - 1) * cotes
        faces += [(dernier + k, dernier + (k + 1) % cotes, len(points) - 1) for k in range(cotes)]
        self.ajouter(points, faces, bouts)

    def ecrire(self, nom, lisse):
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces)
        maillage = bpy.data.meshes.new("Depot")
        self.bm.to_mesh(maillage)
        self.bm.free()
        for p in maillage.polygons:
            p.use_smooth = lisse
        objet = bpy.data.objects.new("Depot", maillage)
        bpy.context.collection.objects.link(objet)
        bpy.ops.object.select_all(action="DESELECT")
        objet.select_set(True)
        bpy.context.view_layer.objects.active = objet
        chemin = os.path.join(SORTIE, f"depot_{nom}.glb")
        bpy.ops.export_scene.gltf(filepath=chemin, export_format="GLB", use_selection=True, export_vertex_color="ACTIVE",
                                  export_all_vertex_colors=True, export_materials="NONE")
        print(f"DEPOT {nom} : {len(maillage.polygons)} triangles")
        bpy.data.objects.remove(objet)


def glacons():
    tas = Tas()
    for cote in (-1, 1):
        for face in (-1, 1):                                        # sous la corniche, devant et derrière
            x = DEDANS - .05
            while x < DEHORS + .12:
                tas.pointe(Vector((cote * x, face * hasard(.60, .67), 3.02)), -HAUT + Vector((hasard(-.05, .05), 0, 0)),
                           random.choice((.16, .22, .35, .5, .75)) * hasard(.8, 1.2), hasard(.03, .06), 5, 3)
                x += hasard(.07, .16)
        for _ in range(5):                                          # sur son côté dehors
            tas.pointe(Vector((cote * (DEHORS + .11), hasard(-.6, .6), 3.02)), -HAUT, hasard(.2, .8), hasard(.03, .06), 5, 3)
    for _ in range(26):                                             # sous la voûte
        a = math.pi * hasard(.16, .84)
        if 5.9 < a / math.pi * 9 < 7.1:
            continue
        tas.pointe(Vector((1.83 * math.cos(a), hasard(-.5, .5), 3.2 + 1.83 * math.sin(a))), -HAUT, hasard(.12, .55) * math.sin(a), hasard(.025, .055), 5, 3)
    for cote, n in ((-1, 5), (1, 8)):                               # au sol, des aiguilles qui remontent
        for _ in range(n):
            tas.pointe(Vector((cote * hasard(1.75, 3.0), random.choice((-1, 1)) * hasard(.8, 1.05), .0)), HAUT + Vector((hasard(-.3, .3), hasard(-.3, .3), 0)),
                       hasard(.15, .45), hasard(.05, .10), 6, 3)
    tas.ecrire("eau", False)


def braises():
    tas = Tas()
    for cote, nombre in ((-1, 34), (1, 22)):
        for i in range(nombre):
            pres = random.random() ** 1.5
            taille = hasard(.12, .30) * (1.1 - .5 * pres)
            centre = Vector((cote * (DEDANS + .3 + hasard(-.55, 1.0)), random.choice((-1, 1)) * (.75 + pres * .7), taille * .4 + (1 - pres) * hasard(0, .28)))
            if i % 7 == 0:                                          # quelques-unes sur la corniche
                centre = Vector((cote * hasard(DEDANS, DEHORS + .1), random.choice((-1, 1)) * .62, 3.2 + taille * .3))
                taille *= .6
            bm = bmesh.new()
            for _ in range(11):
                q = Vector([random.gauss(0, 1) for _ in range(3)]).normalized() * hasard(.75, 1.1)
                bm.verts.new((q.x * 1.2, q.y, q.z * .75))
            creux = bmesh.ops.convex_hull(bm, input=bm.verts[:])
            bmesh.ops.delete(bm, geom=[v for v in set(creux["geom_interior"] + creux["geom_unused"]) if isinstance(v, bmesh.types.BMVert)], context="VERTS")
            tour = Matrix.Rotation(hasard(0, math.tau), 3, "Z")
            bm.verts.index_update()
            points = [centre + tour @ (v.co * taille) for v in bm.verts]
            tas.ajouter(points, [[v.index for v in f.verts] for f in bm.faces], [min(1, max(0, .5 + v.co.z * .6)) for v in bm.verts])
            bm.free()
    tas.ecrire("feu", False)


def sable():
    tas = Tas()
    for cote, haut, large in ((-1, 1.05, 1.75), (1, .55, 1.35)):    # un tas de chaque côté, jamais pareils
        for face in (-1, 1):
            h, l = haut * (1 if face == -1 else .6), large * (1 if face == -1 else .75)
            nx, ny = 16, 10
            points, bouts, faces = [], [], []
            for j in range(ny + 1):
                for i in range(nx + 1):
                    u, v = i / nx * 2 - 1, j / ny
                    x, y = 2.25 + u * l, .45 + v * l * 1.05
                    pente = max(0.0, 1 - math.hypot(u, v) ** 1.25)
                    vague = noise.noise(Vector((x * 1.4, y * 1.4, cote * 3 + face))) * .22 * pente + math.sin(x * 9 + y * 4) * .012 * pente
                    points.append(Vector((cote * x, face * y, h * pente ** 1.15 + vague - .03)))
                    bouts.append(pente)
            for j in range(ny):
                for i in range(nx):
                    a = j * (nx + 1) + i
                    if max(bouts[a], bouts[a + 1], bouts[a + nx + 1], bouts[a + nx + 2]) <= 0:
                        continue
                    f = (a, a + 1, a + nx + 2, a + nx + 1)
                    faces.append(f if cote * face > 0 else f[::-1])
            tas.ajouter(points, faces, bouts)
    bmesh.ops.delete(tas.bm, geom=[v for v in tas.bm.verts if not v.link_faces], context="VERTS")
    tas.ecrire("terre", True)


def plumes():
    tas = Tas()

    def plume(pied, vers, longueur, large, courbe):
        vers = vers.normalized()
        travers = vers.cross(Vector((hasard(-.3, .3), 1, hasard(-.2, .2)))).normalized()
        plat = travers.cross(vers)
        points, bouts, uvs, faces = [], [], [], []
        n = 9
        for i in range(n + 1):
            t = i / n
            milieu = pied + vers * longueur * t + (plat * .35 + travers * .65) * courbe * t * t * longueur
            demi = large * (.10 if t < .12 else min(1, (t - .08) * 3.4) * (1 - max(0, t - .55) ** 2 * 4.6))
            for k, u in ((-1, 0.0), (0, .5), (1, 1.0)):
                points.append(milieu + travers * k * max(demi, .006) * (1.0 if k < 0 else .72) + plat * abs(k) * -.12 * demi)
                bouts.append(t)
                uvs.append((u, t))
        for i in range(n):
            for k in (0, 1):
                a = i * 3 + k
                faces.append((a, a + 1, a + 4, a + 3))
        tas.ajouter(points, faces, bouts, uvs)
    for cote in (-1, 1):
        for face in (-1, 1):
            for i in range(4 if cote * face > 0 else 3):            # en éventail, dans le joint de la corniche
                plume(Vector((cote * (2.35 + i * .10), face * .56, 3.16)), Vector((cote * (.25 + i * .34), face * .45, 1.0 - i * .22)),
                      hasard(.95, 1.35), hasard(.10, .14), cote * -.25)
    for i in range(6):                                              # là où manque une pierre
        a = math.pi * hasard(6.05, 6.9) / 9
        plume(Vector((2.2 * math.cos(a), hasard(-.4, .4), 3.2 + 2.2 * math.sin(a))), Vector((math.cos(a) + hasard(-.4, .2), hasard(-.5, .5), math.sin(a) + hasard(-.2, .4))),
              hasard(.7, 1.1), hasard(.09, .12), hasard(-.3, .3))
    for _ in range(5):                                              # tombées sur le seuil
        plume(Vector((hasard(-1.5, 1.5), hasard(-1.0, 1.0), .075)), Vector((hasard(-1, 1), hasard(-1, 1), .02)), hasard(.6, .9), .10, .1)
    tas.ecrire("air", True)


def eclats():
    tas = Tas()
    for x, z, sens, n in ((-.25, 5.95, (-.35, 1), 4), (.3, 5.9, (.4, 1), 4), (2.7, 4.1, (1, .5), 4), (-2.66, 2.3, (-1, .45), 4), (2.65, 1.5, (1, .6), 3)):
        for i in range(n):
            pied = Vector((x + hasard(-.15, .15), hasard(-.42, .42), z + hasard(-.18, .12)))
            vers = Vector((sens[0] + hasard(-.45, .45), hasard(-.6, .6), sens[1] + hasard(-.3, .3)))
            tas.pointe(pied - vers.normalized() * .12, vers, hasard(.55, 1.15) * (1.3 if i == 0 else .8), hasard(.08, .15), 5, 3, .35, 0.0, .55)
    for _ in range(12):                                             # plantés dans le sol autour
        a = hasard(0, math.tau)
        pied = Vector((random.choice((-1, 1)) * (2.5 + .8 * math.cos(a)), 1.1 * math.sin(a), -.05))
        tas.pointe(pied, HAUT + Vector((hasard(-.6, .6), hasard(-.6, .6), 0)), hasard(.3, .9), hasard(.07, .13), 5, 3, .35, 0.0, .55)
    tas.ecrire("foudre", False)


bpy.ops.wm.read_factory_settings(use_empty=True)
for graine, faire in enumerate((plumes, glacons, braises, sable, eclats)):
    random.seed(20 + graine)
    faire()
