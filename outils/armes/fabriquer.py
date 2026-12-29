"""Fabrique les armes réalistes du héros : assets/armes_heros/*.glb.

Départ : les modèles de banque/polyhaven/armes et banque/objaverse/armes (auteurs et
licences dans leur SOURCES.md). Chaque arme est tournée, mise à la taille et posée
dans la main comme celles de KayKit, puis patinée ; les armes du Néant sont noircies,
avec une lueur violette. Avec Blender en module Python (bpy 5) :

    python3 outils/armes/fabriquer.py <dossier> [epee hache_neant ...]

Repère de sortie : la main à zéro, la lame ou le manche vers +Y, le tranchant vers -X,
la face du bouclier et l'avant de l'arbalète vers +Z ; l'arc est couché selon Z, la
corde vers -X.
"""
import json
import os
import struct
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

BANQUE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../banque")
POLYHAVEN = BANQUE + "/polyhaven/armes/%s.glb"
OBJAVERSE = BANQUE + "/objaverse/armes/%s.glb"
EPEES = OBJAVERSE % "historical-swords_3e2ceaa963f54f3aadc475e1940a2728"
ARBALETE = OBJAVERSE % "medieval-crossbow_cc36ed347db340d59bd2ec7b06ae0d63"
BATON_CRANE = OBJAVERSE % "skull-staff_0dfda2514e4849cdb60b153808b5f65c"
BATON_TORSADE = OBJAVERSE % "staff_c0db56fb5645452893959ce0fa8418c8"

# fichier : le modèle de départ
# objets  : ceux qu'on garde, par le début de leur nom ("=nom" : le nom exact) ; None = tous
# axes    : les directions du modèle qui deviennent X, Y et Z (deux suffisent) ;
#           ("long", matière, sens) = la longueur mesurée de cette matière
# prise   : ("manche", hauteur), ("fut", distance à la crosse), ("arc", 0) ou ("bouclier", décalage)
# longueur: la plus grande dimension finie, en unités KayKit (le héros les réduit de 0,7), avant « tete »
# image   : côté maximal des images, en pixels
# tete    : (hauteur au-dessus de la main, facteur) : tout ce qui dépasse est réduit
FER = dict(objets=None, axes=((0, 0, -1), (0, 1, 0), None), prise=("manche", .15), longueur=1.20)
DAGUE = dict(fichier=POLYHAVEN % "ornate_medieval_dagger", objets=["=ornate_medieval_dagger"],
             axes=((1, 0, 0), (0, 1, 0), None), prise=("manche", .101), longueur=.80)
TIR = dict(fichier=ARBALETE, objets=None, longueur=1.16, prise=("fut", .42),
           axes=(("long", "Rope", (1, 0, 0)), None, ("long", "Wood", (0, 0, 1))))
ARC = dict(fichier=OBJAVERSE % "medieval-bow_4909c74fb03645ac99ca11ddfd036c2a", objets=None, longueur=1.97,
           axes=((-1, 0, 0), None, (0, 1, 0)), prise=("arc", 0), image=1024)
BATON = dict(objets=None, axes=((0, 0, 1), (0, 1, 0), None), prise=("manche", 1.35), longueur=2.78)
EPEE = dict(fichier=EPEES, axes=((1, 0, 0), (0, 0, -1), None), elargir=(1.2, 1, 1.2))
ARMES = {
    "epee": dict(EPEE, objets=["ArmingSword"], prise=("manche", .171), longueur=1.60),
    "epee_neant": dict(EPEE, objets=["BastardSword"], prise=("manche", .187), longueur=1.76),
    "hache": dict(FER, fichier=POLYHAVEN % "wooden_axe", bois=(.62, .25)),
    "hache_neant": dict(FER, fichier=POLYHAVEN % "wooden_axe_03", bois=(.8, .1)),
    "dague": DAGUE,
    "dague_neant": DAGUE,
    "arbalete": TIR,
    "arbalete_neant": dict(TIR, eclat=(93, 99.5)),
    "baton_crane": dict(BATON, fichier=BATON_CRANE, longueur=3.0, tete=(.70, .66)),
    "baton_crane_neant": dict(BATON, fichier=BATON_CRANE, longueur=3.0, tete=(.70, .66)),
    "baton_torsade": dict(BATON, fichier=BATON_TORSADE),
    "baton_torsade_neant": dict(BATON, fichier=BATON_TORSADE),
    "ecu": dict(fichier=POLYHAVEN % "kite_shield", objets=None, axes=(None, (0, 1, 0), (0, 0, 1)),
                prise=("bouclier", .11), longueur=1.30, image=768, elargir=(1.25, 1, 1.1)),
    "arc": ARC,
    "arc_neant": dict(ARC, eclat=(90, 99.7)),
    "fleche": dict(fichier=OBJAVERSE % "quiver-and-arrows_c37ece27d1c04aa68f45b813e7a2e04e", objets=["Fleche_LP001"],
                   axes=((1, 0, 0), ("long", "01", (0, -1, 0)), None), prise=("manche", .38), longueur=.75),
    "bouclier_rond": dict(fichier=OBJAVERSE % "viking-shield_2b6ae51fbc5e4349a47c63f9f0497fae", objets=None,
                          axes=(None, (0, 1, 0), (0, 0, 1)), prise=("bouclier", 0), longueur=.88, image=1024),
}
VIOLET = (.42, .16, .85)
VERS_GLTF = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))  # le repère de Blender vers celui de Godot


def points(objets):
    return np.concatenate([np.array([tuple(VERS_GLTF @ o.matrix_world @ v.co) for v in o.data.vertices])
                           for o in objets])


def direction(axe, objets):
    """Une direction donnée, ou la longueur mesurée d'une matière."""
    if axe is None:
        return None
    if axe[0] != "long":
        return Vector(axe).normalized()
    _, matiere, sens = axe
    p = points([o for o in objets if any(s.material and s.material.name.startswith(matiere)
                                         for s in o.material_slots)])
    _, axes = np.linalg.eigh(np.cov((p - p.mean(0)).T))
    trouve = Vector(axes[:, 2])
    return -trouve if trouve.dot(Vector(sens)) < 0 else trouve


def redresser(axes, objets):
    x, y, z = [direction(a, objets) for a in axes]
    if z is None:
        x = (x - y * x.dot(y)).normalized()
        z = x.cross(y)
    elif y is None:
        x = (x - z * x.dot(z)).normalized()
        y = z.cross(x)
    else:
        y = (y - z * y.dot(z)).normalized()
        x = y.cross(z)
    return Matrix((x, y, z)).to_4x4()


def milieu(p, axe):
    return (p[:, axe].min() + p[:, axe].max()) / 2


def main(p, prise, longueur):
    """Où passe la main, dans le modèle redressé et mis à la taille."""
    genre, d = prise
    bas, centre = p.min(0), (p.min(0) + p.max(0)) / 2
    if genre == "manche":  # le milieu du manche, dans une tranche autour de la main
        s = p[abs(p[:, 1] - (bas[1] + d)) < .06]
        s = s if len(s) else p  # aucun point à cette hauteur : l'axe de l'arme entière
        return Vector((milieu(s, 0), bas[1] + d, milieu(s, 2)))
    if genre == "fut":  # sous le fût, sans l'arc ni la corde
        s = p[(abs(p[:, 2] - (bas[2] + d)) < .05) & (abs(p[:, 0] - np.median(p[:, 0])) < .08)]
        return Vector((milieu(s, 0), milieu(s, 1), bas[2] + d))
    if genre == "arc":  # le milieu de la poignée, sans la corde
        s = p[(abs(p[:, 2] - centre[2]) < .05) & (p[:, 0] > centre[0] - .03)]
        return Vector((milieu(s, 0), milieu(s, 1), centre[2]))
    # Le dos de la planche, au bord, à 2 cm de la main.
    bord = p[np.hypot(p[:, 0] - centre[0], p[:, 1] - centre[1]) > .3 * longueur]
    return Vector((centre[0], centre[1] - d, np.percentile(bord[:, 2], 3) - .02))


def placer(nom, fiche, objets):
    tour = redresser(fiche["axes"], objets)
    p = np.array([tuple(tour @ Vector(q)) for q in points(objets)])
    taille = p.max(0) - p.min(0)
    k = fiche["longueur"] / (taille[2] if fiche["prise"][0] == "fut" else taille.max())
    place = (Matrix.Translation(-main(p * k, fiche["prise"], fiche["longueur"])) @ Matrix.Scale(k, 4) @ tour)
    place = Matrix.Diagonal((*fiche.get("elargir", (1, 1, 1)), 1)) @ place
    for o in objets:
        o.matrix_world = VERS_GLTF.inverted() @ place @ VERS_GLTF @ o.matrix_world
    bpy.context.view_layer.update()
    return place, k


def lire(image):
    a = np.empty(image.size[0] * image.size[1] * 4, "f4")
    image.pixels.foreach_get(a)
    return a.reshape(-1, 4)


def ecrire(image, couleurs, pixels):
    pixels = pixels.copy()
    pixels[:, :3] = np.clip(couleurs, 0, 1)
    image.pixels.foreach_set(pixels.ravel())
    image.update()
    image.pack()


def forger(matiere, neant):
    """Le bâton torsadé n'a pas d'image : du fer forgé, du bronze, et un cristal."""
    arbre = matiere.node_tree
    p = arbre.nodes["Principled BSDF"]
    for lien in list(p.inputs["Base Color"].links) + list(p.inputs["Alpha"].links):
        arbre.links.remove(lien)
    p.inputs["Alpha"].default_value = 1
    matiere.surface_render_method = "DITHERED"
    cristal = matiere.name.startswith(("03", "04"))
    if cristal:
        couleur = (.045, .015, .09) if neant else (.20, .23, .24)
    elif matiere.name.startswith("01"):
        couleur = (.025, .024, .03) if neant else (.10, .095, .09)
    else:
        couleur = (.05, .035, .075) if neant else (.23, .17, .10)
    p.inputs["Base Color"].default_value = (*couleur, 1)
    p.inputs["Metallic"].default_value = 0. if cristal else .85
    p.inputs["Roughness"].default_value = .12 if cristal else .5
    p.inputs["Emission Color"].default_value = (*VIOLET, 1)
    p.inputs["Emission Strength"].default_value = .45 if cristal and neant else 0


def image_de(entree):
    """Le nœud image qui nourrit cette entrée de la matière, ou None."""
    noeud = entree.links[0].from_node if entree.links else None
    while noeud is not None and noeud.type != "TEX_IMAGE":
        noeud = next((lien.from_node for e in noeud.inputs for lien in e.links), None)
    return noeud


def ternir_la_pointe(p, c, gris):
    """La pointe de la flèche, blanche et polie comme un miroir, devient de l'acier usé."""
    carte = image_de(p.inputs["Roughness"]).image
    pixels = lire(carte)
    reglages = pixels[:, :3].copy()
    reglages[:, 1] = np.maximum(reglages[:, 1], .5)
    ecrire(carte, reglages, pixels)
    return np.where(gris > .6, c * np.array([[.42, .40, .38]]), c)


def patiner(nom, fiche, matiere, deja):
    arbre = matiere.node_tree
    p = arbre.nodes["Principled BSDF"]
    noeud = image_de(p.inputs["Base Color"])
    if noeud is None or noeud.image.name in deja:
        return
    image = noeud.image
    deja.add(image.name)
    pixels = lire(image)
    c = pixels[:, :3].copy()
    gris = c.mean(1, keepdims=True)
    if "bois" in fiche:  # un bois plus sombre et moins orange
        clarte, passe = fiche["bois"]
        c = np.where((c[:, 0] > c[:, 2] * 1.35)[:, None], (c * (1 - passe) + gris * passe) * clarte, c)
    if nom == "ecu":  # une peinture passée
        c = (c * .7 + gris * .3) * np.array([[.62, .60, .55]])
    if nom == "fleche":
        c = ternir_la_pointe(p, c, gris)
    if nom.startswith("epee") and "Steel" in matiere.name:
        c = np.clip(c * (.50 / max(c.mean(), .01)), 0, 1)
        p.inputs["Metallic"].default_value = .7
    if nom.endswith("_neant"):  # noircie ; seuls ses reflets les plus clairs luisent
        gris = c.mean(1, keepdims=True)
        bas, haut = [np.percentile(gris, q) for q in fiche.get("eclat", (80, 99))]
        lueur = np.clip((gris - bas) / max(haut - bas, 1e-3), 0, 1) ** 2
        c = (gris * .75 + c * .25) * np.array([[.36, .35, .40]])
        carte = bpy.data.images.new("lueur_" + nom + "_" + matiere.name, *image.size)
        ecrire(carte, lueur * np.array([VIOLET]), np.ones_like(pixels))
        noeud = arbre.nodes.new("ShaderNodeTexImage")
        noeud.image = carte
        arbre.links.new(noeud.outputs["Color"], p.inputs["Emission Color"])
        p.inputs["Emission Strength"].default_value = 0 if matiere.name.startswith("Rope") else .8
    ecrire(image, c, pixels)


def allumer_le_regard(place, k, objets):
    """Deux lueurs au fond des orbites du crâne."""
    matiere = bpy.data.materials.new("regard")
    matiere.use_nodes = True
    p = matiere.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (.05, .01, .1, 1)
    p.inputs["Emission Color"].default_value = (.45, .14, 1, 1)
    p.inputs["Emission Strength"].default_value = 2.2
    for x in (-.075, .075):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=.042 * k)
        oeil = bpy.context.object
        oeil.data.materials.append(matiere)
        oeil.location = VERS_GLTF.inverted() @ place @ Vector((x, .765, .06))
        objets.append(oeil)
    bpy.context.view_layer.update()


def reduire_la_tete(arme, hauteur, facteur):
    """Le crâne d'origine est plus gros que la tête du héros."""
    for v in arme.data.vertices:  # Z est vers le haut dans Blender
        if v.co.z > hauteur:
            v.co = Vector((0, 0, hauteur)) + (v.co - Vector((0, 0, hauteur))) * facteur


def decouper(fichier):
    """Des plumes découpées, pas transparentes : elles gardent leur ombre et se dessinent dans l'ordre."""
    with open(fichier, "rb") as f:
        octets = f.read()
    fin = 20 + struct.unpack("<I", octets[12:16])[0]
    contenu = json.loads(octets[20:fin])
    for matiere in contenu["materials"]:
        matiere.update(alphaMode="MASK", alphaCutoff=.5)
    texte = json.dumps(contenu, separators=(",", ":")).encode()
    texte += b" " * (-len(texte) % 4)
    with open(fichier, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 20 + len(texte) + len(octets) - fin))
        f.write(struct.pack("<I4s", len(texte), b"JSON") + texte + octets[fin:])


def fabriquer(nom, fiche, dossier):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=fiche["fichier"])
    bpy.context.view_layer.update()
    gardes = fiche["objets"]
    objets = [o for o in bpy.context.scene.objects if o.type == "MESH" and (gardes is None or any(
        o.name == g[1:] if g[0] == "=" else o.name.startswith(g) for g in gardes))]
    for o in objets:
        monde = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = monde
    for o in list(bpy.context.scene.objects):
        if o not in objets:
            bpy.data.objects.remove(o)
    place, k = placer(nom, fiche, objets)
    cote = fiche.get("image", 512)
    for image in bpy.data.images:
        if image.size[0] > cote:
            image.scale(cote, max(1, round(image.size[1] * cote / image.size[0])))
    deja = set()
    for matiere in {s.material for o in objets for s in o.material_slots if s.material}:
        if "torsade" in nom:
            forger(matiere, nom.endswith("_neant"))
        else:
            patiner(nom, fiche, matiere, deja)
    if nom == "baton_crane_neant":
        allumer_le_regard(place, k, objets)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objets:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objets[0]
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(objets) > 1:
        bpy.ops.object.join()
    arme = bpy.context.view_layer.objects.active
    arme.name = arme.data.name = nom
    if "tete" in fiche:
        reduire_la_tete(arme, *fiche["tete"])
    p = points([arme])
    fichier = os.path.join(dossier, nom + ".glb")
    bpy.ops.export_scene.gltf(filepath=fichier, export_format="GLB", use_selection=True,
                              export_image_format="JPEG", export_image_quality=85, export_animations=False)
    if nom == "fleche":
        decouper(fichier)
    print("fait :", nom, os.path.getsize(fichier) // 1024, "Ko,", len(arme.data.polygons), "faces, de",
          p.min(0).round(2), "à", p.max(0).round(2))


if __name__ == "__main__":
    suite = [a for a in sys.argv[1:] if a != "--"]
    os.makedirs(suite[0], exist_ok=True)
    for nom, fiche in ARMES.items():
        if len(suite) == 1 or nom in suite[1:]:
            fabriquer(nom, fiche, suite[0])
