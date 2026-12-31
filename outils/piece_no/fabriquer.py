#!/usr/bin/python3 -I
"""Fabrique une pièce du bord nord-ouest (carte d'essai) à partir du modèle libre d'origine.

Hors liste.

    python3 -I outils/piece_no/fabriquer.py <modele_d_origine.glb> assets/epave/epave.glb

Modèle d'origine : « ufo(spaceship) », MAD_DUDE, Sketchfab, CC-BY 4.0
(https://sketchfab.com/3d-models/ufospaceship-77a99a30b7eb42a3b7017dd97e5885b1), pris par Objaverse.
Le programme le couche, l'enfonce, écrase son bord avant, brise sa coupole et ajoute la terre
soulevée, le sillon et les débris. Tout se fait au même endroit : le sol est z = 0 (y = 0 dans Godot),
l'engin a glissé vers +X. Rien n'est tiré au hasard : deux passes donnent le même fichier.
Il faut le module Python bpy (Blender).
"""
import math
import sys

import bpy  # avant bmesh et mathutils, qu'il apporte
import bmesh
import mathutils
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

DIAMETRE_M = 9.0       # de bord à bord, une fois redressé
PENTE_DEG = 14.0       # le nez dans la terre
ENFOUI_M = 0.1         # le centre sous le sol
ECRASE_M = 0.9         # le bord avant replié
SILLON_M = 26.0        # la trace derrière lui
GRAINE = 7
BRECHE_DEG = 80.0      # où la coupole est ouverte, autour de l'axe (0 : devant)
FUSIL_XY = (-0.35, 1.45)  # où le fusil est tombé, sous la coupole, côté brèche (avant redressé : m)

# Ce qu'est chaque pièce du modèle d'origine.
PIECES = {"Material.002": "Coque", "material": "Coque", "Material.005": "Coque",
          "glass": "Verre", "big_light": "Feux", "light": "Feux", "Material.004": "Machine"}


def bruit(p: Vector, f: float) -> float:
    return noise.noise(p * f + Vector((GRAINE * 3.1, GRAINE * 1.7, GRAINE * 0.3)))


def importer(chemin: str) -> list:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=chemin)
    mailles = [o for o in bpy.data.objects if o.type == "MESH"]
    for o in mailles:
        o.data.transform(o.matrix_world)
        o.parent = None
        o.matrix_world = mathutils.Matrix.Identity(4)
    for o in [o for o in bpy.data.objects if o.type != "MESH"]:
        bpy.data.objects.remove(o)
    return mailles


# Le disque a son épaisseur la plus faible le long de son axe : on le redresse dessus.
def redresser(mailles: list) -> None:
    coque = max(mailles, key=lambda o: len(o.data.vertices))
    pts = [v.co.copy() for v in coque.data.vertices]
    milieu = sum(pts, Vector()) / len(pts)
    cov = mathutils.Matrix(((0.0,) * 3,) * 3)
    for p in pts:
        d = p - milieu
        for i in range(3):
            for j in range(3):
                cov[i][j] += d[i] * d[j]
    # Le plus petit axe propre, par itération inverse (la matrice est petite et symétrique).
    inv = (cov + mathutils.Matrix.Identity(3) * 1e-6).inverted()
    axe = Vector((0.3, 0.5, 0.8))
    for _ in range(60):
        axe = (inv @ axe).normalized()
    verre = [o for o in mailles if o.data.materials and o.data.materials[0].name == "glass"][0]
    haut = sum((v.co for v in verre.data.vertices), Vector()) / len(verre.data.vertices)
    if (haut - milieu).dot(axe) < 0:
        axe = -axe
    tour = axe.rotation_difference(Vector((0, 0, 1))).to_matrix().to_4x4()
    for o in mailles:
        o.data.transform(mathutils.Matrix.Translation(-milieu))
        o.data.transform(tour)
    rayon = max(Vector((v.co.x, v.co.y)).length for v in coque.data.vertices)
    for o in mailles:
        o.data.transform(mathutils.Matrix.Scale(DIAMETRE_M / 2 / rayon, 4))


def reunir(mailles: list) -> dict:
    groupes = {}
    for o in mailles:
        nom = PIECES.get(o.data.materials[0].name if o.data.materials else "", "Coque")
        groupes.setdefault(nom, []).append(o)
    pieces = {}
    for nom, objets in groupes.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in objets:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objets[0]
        if len(objets) > 1:
            bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active
        o.name = o.data.name = nom
        pieces[nom] = o
    return pieces


# Le bord avant (+X) se replie vers le bas et vers l'arrière ; des bosses partout ailleurs.
def ecraser(o) -> None:
    r = DIAMETRE_M / 2
    bosses = [Vector((-1.9, 2.4, 0.9)), Vector((-2.8, -1.6, 0.6)), Vector((0.6, -3.4, 0.4)), Vector((1.2, 3.3, 0.5))]
    for v in o.data.vertices:
        p = v.co
        t = max(0.0, (p.x - r * 0.3) / (r * 0.7))
        froisse = bruit(p, 1.3) * 0.5 + bruit(p, 3.7) * 0.25
        p.x -= t * t * ECRASE_M * (0.8 + 0.4 * froisse)
        p.z -= t * t * ECRASE_M * 0.55 - t * froisse * 0.35
        p.y *= 1.0 - 0.06 * t
        for b in bosses:
            d = (Vector((p.x, p.y, 0)) - Vector((b.x, b.y, 0))).length
            if d < 0.9:
                p.z -= (1 - d / 0.9) ** 2 * 0.18 * math.copysign(1, p.z)
        p.z += bruit(p, 2.2) * 0.035


# Une brèche dans la coupole, sur le côté qui reste hors de terre, aux bords dentelés.
def briser(o) -> None:
    bm = bmesh.new()
    bm.from_mesh(o.data)
    perdus = []
    for f in bm.faces:
        c = f.calc_center_median()
        angle = math.degrees(math.atan2(c.y, c.x)) - BRECHE_DEG
        dents = bruit(c, 2.6) * 30 + bruit(c, 7.0) * 10
        if abs(angle) < 44 + dents and c.z < 1.9 + bruit(c, 3.0) * 0.5:
            perdus.append(f)
    bmesh.ops.delete(bm, geom=perdus, context="FACES")
    bm.to_mesh(o.data)
    bm.free()


def coucher(pieces: dict) -> None:
    tour = mathutils.Matrix.Rotation(math.radians(PENTE_DEG), 4, "Y")
    for o in pieces.values():
        o.data.transform(tour)
        o.data.transform(mathutils.Matrix.Translation((0, 0, -ENFOUI_M)))


def nouvelle(nom: str, bm) -> object:
    m = bpy.data.meshes.new(nom)
    bm.to_mesh(m)
    bm.free()
    o = bpy.data.objects.new(nom, m)
    bpy.context.scene.collection.objects.link(o)
    mat = bpy.data.materials.get(nom) or bpy.data.materials.new(nom)
    m.materials.append(mat)
    return o


# Le bord de la coque au ras du sol, angle par angle (degrés -> rayon), là où elle entre en terre.
def contour_au_sol(coque) -> dict:
    bords = {}
    for v in coque.data.vertices:
        if abs(v.co.z) < 0.35:
            a = int(math.degrees(math.atan2(v.co.y, v.co.x)) // 5) * 5
            bords[a] = max(bords.get(a, 0.0), Vector((v.co.x, v.co.y)).length)
    return bords


# La terre repoussée devant et sur les côtés : un bourrelet qui couvre l'entrée de la coque.
def bourrelet(coque) -> object:
    bords = contour_au_sol(coque)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new()
    anneaux, rangs = 72, 9
    grille = []
    for i in range(anneaux + 1):
        a = -180 + 360 * i / anneaux
        cle = int(a // 5) * 5 if a < 180 else 175
        bord = bords.get(cle)
        if bord is None:
            voisins = [bords[k] for k in bords if abs(k - cle) <= 10]
            bord = max(voisins) if voisins else None
        devant = max(0.0, math.cos(math.radians(a)))
        rang = []
        for j in range(rangs + 1):
            u = j / rangs
            if bord is None:
                r, z = 0.0, -0.5  # rien ici : la face est retirée plus bas
            else:
                large = 1.3 + 2.4 * devant
                r = bord - 0.35 + u * large
                d = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0)) * r
                haut = (0.45 + 1.05 * devant) * math.sin(math.pi * min(1.0, u * 1.25)) ** 0.8
                z = haut * (0.8 + 0.4 * bruit(d, 0.9)) + bruit(d, 3.3) * 0.08 - 0.05
                if j == rangs:
                    z = -0.06
            x, y = math.cos(math.radians(a)) * r, math.sin(math.radians(a)) * r
            rang.append(bm.verts.new((x, y, z)))
        grille.append(rang)
    for i in range(anneaux):
        for j in range(rangs):
            if grille[i][j].co.z < -0.4 or grille[i + 1][j].co.z < -0.4:
                continue
            f = bm.faces.new((grille[i][j], grille[i + 1][j], grille[i + 1][j + 1], grille[i][j + 1]))
            for boucle in f.loops:
                boucle[uv].uv = (boucle.vert.co.x / 8.0, boucle.vert.co.y / 8.0)
    bm.normal_update()
    return nouvelle("Terre", bm)


# Le sillon : deux lèvres de terre derrière l'engin, qui s'effacent au loin.
def sillon(bm, uv) -> None:
    pas = 40
    for cote in (-1, 1):
        lignes = []
        for i in range(pas + 1):
            t = i / pas
            x = -DIAMETRE_M * 0.42 - t * SILLON_M
            demi = DIAMETRE_M * 0.34 * (1 - 0.5 * t)
            haut = 0.5 * (1 - t) ** 1.2
            ligne = []
            for k, (dy, dz) in enumerate(((-1.1, -0.05), (0.0, 1.0), (1.6, -0.05))):
                p = Vector((x, cote * (demi + dy), 0))
                z = dz * haut * (0.75 + 0.5 * bruit(p, 1.1)) if dz > 0 else dz
                ligne.append(bm.verts.new((p.x, p.y, z)))
            lignes.append(ligne)
        for i in range(pas):
            for k in range(2):
                quad = (lignes[i][k], lignes[i + 1][k], lignes[i + 1][k + 1], lignes[i][k + 1])
                f = bm.faces.new(quad if cote > 0 else quad[::-1])
                for boucle in f.loops:
                    boucle[uv].uv = (boucle.vert.co.x / 8.0, boucle.vert.co.y / 8.0)


# La terre brûlée sous l'engin et le long du sillon : UV de 0 à 1, l'ombre est une ellipse.
def sol_brule() -> object:
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new()
    x0, x1 = -DIAMETRE_M * 0.42 - SILLON_M - 3, DIAMETRE_M * 1.1
    y0, y1 = -DIAMETRE_M * 1.0, DIAMETRE_M * 1.0
    n = 4
    vs = [[bm.verts.new((x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * j / n, 0.04)) for j in range(n + 1)] for i in range(n + 1)]
    for i in range(n):
        for j in range(n):
            f = bm.faces.new((vs[i][j], vs[i + 1][j], vs[i + 1][j + 1], vs[i][j + 1]))
            for boucle in f.loops:
                c = boucle.vert.co
                boucle[uv].uv = ((c.x - x0) / (x1 - x0), (c.y - y0) / (y1 - y0))
    return nouvelle("Sol", bm)


# Des plaques arrachées, semées dans le sillon.
def debris() -> object:
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new()
    hasard = __import__("random").Random(GRAINE)
    for i in range(9):
        t = (i + hasard.random()) / 9
        centre = Vector((-DIAMETRE_M * 0.45 - t * SILLON_M * 0.8, hasard.uniform(-2.2, 2.2), 0.05))
        taille = Vector((hasard.uniform(0.4, 1.1), hasard.uniform(0.3, 0.7), 0.035))
        tour = mathutils.Euler((hasard.uniform(-0.5, 0.5), hasard.uniform(-0.4, 0.4), hasard.uniform(0, math.tau))).to_matrix()
        res = bmesh.ops.create_cube(bm, size=1.0)
        for v in res["verts"]:
            p = Vector((v.co.x * taille.x, v.co.y * taille.y, v.co.z * taille.z))
            p.z += (p.x * p.x) * 0.25 * hasard.uniform(-1, 1)  # plaque pliée
            v.co = tour @ p + centre
    for f in bm.faces:
        for boucle in f.loops:
            boucle[uv].uv = (boucle.vert.co.x, boucle.vert.co.y)
    return nouvelle("Debris", bm)


# La terre entrée par l'avant sous la coupole : elle couvre le plancher là où il passe sous le sol.
def terre_dedans(bm, uv) -> None:
    n = 14
    vs = []
    for i in range(n + 1):
        ligne = []
        for j in range(n + 1):
            x = 0.2 + 2.3 * i / n
            y = -2.3 + 4.6 * j / n
            dans = max(0.0, 1.0 - (x * x + y * y) / (2.25 * 2.25))
            monte = max(0.0, (x - 0.2) / 2.3) ** 1.3
            z = 0.04 + (0.15 + 0.95 * monte) * min(1.0, dans * 4.0) + bruit(Vector((x, y, 0)), 2.8) * 0.06
            ligne.append(bm.verts.new((x, y, z if dans > 0 else -0.3)))
        vs.append(ligne)
    for i in range(n):
        for j in range(n):
            if min(vs[i][j].co.z, vs[i + 1][j].co.z, vs[i + 1][j + 1].co.z, vs[i][j + 1].co.z) < -0.2:
                continue
            f = bm.faces.new((vs[i][j], vs[i + 1][j], vs[i + 1][j + 1], vs[i][j + 1]))
            for boucle in f.loops:
                boucle[uv].uv = (boucle.vert.co.x / 8.0, boucle.vert.co.y / 8.0)


# Un repère vide que Godot retrouve par son nom.
def repere(nom: str, place: Vector, tour=(0.0, 0.0, 0.0)) -> None:
    o = bpy.data.objects.new(nom, None)
    o.location = place
    o.rotation_euler = tour
    bpy.context.scene.collection.objects.link(o)


# Le plancher sous ce point (x, y), dans l'épave couchée.
def plancher(coque, x: float, y: float) -> Vector:
    bm = bmesh.new()
    bm.from_mesh(coque.data)
    arbre = BVHTree.FromBMesh(bm)
    bm.free()
    touche = arbre.ray_cast(Vector((x, y, 5.0)), Vector((0, 0, -1)))[0]
    return touche if touche is not None else Vector((x, y, 0.3))


def principal(source: str, sortie: str) -> None:
    mailles = importer(source)
    redresser(mailles)
    pieces = reunir(mailles)
    ecraser(pieces["Coque"])
    ecraser(pieces["Feux"])
    briser(pieces["Verre"])
    coucher(pieces)
    pente = math.radians(PENTE_DEG)
    fusil = Vector((FUSIL_XY[0] * math.cos(pente), FUSIL_XY[1], 0))
    repere("PlaceDuFusil", plancher(pieces["Coque"], fusil.x, fusil.y), (0.0, pente, math.radians(25)))
    repere("Breche", Vector((math.cos(math.radians(BRECHE_DEG)) * 1.6, math.sin(math.radians(BRECHE_DEG)) * 1.6, 1.0)))
    repere("Fente", Vector((DIAMETRE_M * 0.5, -1.2, 0.3)))
    terre = bourrelet(pieces["Coque"])
    bm = bmesh.new()
    bm.from_mesh(terre.data)
    uv = bm.loops.layers.uv.active
    terre_dedans(bm, uv)
    bm.normal_update()
    bm.to_mesh(terre.data)
    bm.free()
    # Le sillon est à part : il est bas, le héros le traverse sans s'y prendre les pieds.
    bm = bmesh.new()
    sillon(bm, bm.loops.layers.uv.new())
    bm.normal_update()
    nouvelle("Sillon", bm)
    sol_brule()
    debris()
    for o in bpy.data.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=sortie, export_format="GLB", export_yup=True, export_apply=True)
    print("épave écrite :", sortie, sorted(o.name for o in bpy.data.objects))


if __name__ == "__main__":
    principal(sys.argv[1], sys.argv[2])
