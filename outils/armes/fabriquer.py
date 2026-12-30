"""Fabrique les armes du héros : assets/armes_heros/<id>.glb et <id>_neant.glb.

Changer d'arme : poser son modèle dans banque/, changer sa ligne dans
outils/armes/armes.json, puis, avec Blender en module Python (bpy) :

    python3 outils/armes/fabriquer.py [epee hache ...] [--vers <dossier>]

Le nom des fichiers ne change pas : rien d'autre n'est à toucher dans le jeu. Le sens
de l'arme est mesuré sur sa forme (le plus long, le plus large, le plus mince) ; sa
version du combat final est tirée du même modèle : bois et fer brûlés, violet au fond
des fissures.

Repère de sortie, celui des armes de KayKit : la main à zéro, la lame ou le manche vers
+Y, le tranchant vers -X, la face du bouclier et l'avant de l'arbalète vers +Z ; l'arc
est couché selon Z, la corde vers -X.
"""
import json
import math
import os
import re
import struct
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

RACINE = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
LIGNES = RACINE + "/outils/armes/armes.json"
SORTIE = RACINE + "/assets/armes_heros"
# Ce que le héros porte est réduit d'autant (« echelle_objets » de heros.json) : les
# longueurs des lignes sont celles que l'on voit, en mètres.
ECHELLE = .7
VIOLET = np.array([.27, .05, .62])
FACES = 9000
IMAGE = 1024
VERS_GLTF = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))  # Blender vers Godot


def ouvrir(ligne):
    """Le modèle de départ, réduit aux morceaux voulus et fondu en un seul objet."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    chemin = os.path.expandvars(ligne["modele"])
    bpy.ops.import_scene.gltf(filepath=chemin if os.path.isabs(chemin) else os.path.join(RACINE, chemin))
    bpy.context.view_layer.update()

    def cite(objet, motifs):
        noms = [objet.name] + [s.material.name for s in objet.material_slots if s.material]
        return any(re.search(m, nom, re.I) for m in motifs for nom in noms)

    gardes = [o for o in bpy.context.scene.objects if o.type == "MESH" and len(o.data.polygons)
              and not o.name.startswith("Icosphere")
              and ("seul" not in ligne or cite(o, ligne["seul"])) and not cite(o, ligne.get("sans", []))]
    if not gardes:
        raise SystemExit("aucun morceau gardé : vérifier « seul » et « sans »")
    for o in gardes:
        o.data = o.data.copy()
        o.data.transform(VERS_GLTF @ o.matrix_world)
        if o.matrix_world.determinant() < 0:  # un morceau en miroir : ses faces sortiraient à l'envers
            o.data.flip_normals()
        o.parent, o.matrix_world = None, Matrix()
    for o in list(bpy.context.scene.objects):
        if o not in gardes:
            bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in gardes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = gardes[0]
    if len(gardes) > 1:
        bpy.ops.object.join()
    arme = bpy.context.view_layer.objects.active
    n = len(arme.data.polygons)
    if n > ligne.get("faces", FACES):
        reduction = arme.modifiers.new("reduction", "DECIMATE")
        reduction.ratio = ligne.get("faces", FACES) / n
        bpy.ops.object.modifier_apply(modifier="reduction")
    return arme


def points(arme):
    p = np.empty(len(arme.data.vertices) * 3)
    arme.data.vertices.foreach_get("co", p)
    return p.reshape(-1, 3)


def mesurer(arme, ligne):
    """Trois directions : vers le bout le plus mince, en travers, puis vers celui qui
    regarde. Ce sont celles de la photo de la galerie : « sens » et « face » (1 ou -1)
    y corrigent une mesure qui se trompe, « tourne » (degrés) la fait pivoter sur place."""
    n = len(arme.data.polygons)
    aires, centres = np.empty(n), np.empty(n * 3)
    arme.data.polygons.foreach_get("area", aires)
    arme.data.polygons.foreach_get("center", centres)
    x = centres.reshape(-1, 3)
    milieu = (aires[:, None] * x).sum(0) / aires.sum()
    x = x - milieu
    axes = np.linalg.eigh((x * aires[:, None]).T @ x / aires.sum())[1][:, ::-1]
    axes = axes[:, ligne.get("axes", [0, 1, 2])]
    if np.linalg.det(axes) < 0:
        axes[:, 2] *= -1
    p = (points(arme) - milieu) @ axes
    long = np.ptp(p[:, 0])
    part = (p[:, 0] - p[:, 0].min()) / long
    large = [np.ptp(p[tranche, 1]) if tranche.sum() > 2 else 0 for tranche in (part <= .4, part >= .6)]
    s = (1 if large[0] >= large[1] else -1) * ligne.get("sens", 1)
    f = ligne.get("face", 1)
    axes = axes @ np.diag([s, s * f, f])
    a = math.radians(ligne.get("tourne", 0))
    return axes @ np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1]])


def orienter(p, genre, axes):
    """Les directions du modèle qui deviennent X, Y et Z."""
    bout, travers, face = axes.T
    if genre == "lame":
        y, z = bout, face
    elif genre == "manche":  # la tête au bout du manche, son tranchant vers -X
        y, z = -bout, face
        x = np.cross(y, z)
        q = p @ x
        haut = p @ y
        manche = np.median(q[haut < np.percentile(haut, 50)])
        if q.max() - manche > manche - q.min():
            z = -z
    elif genre == "tir":
        z, y = -bout, face
    elif genre == "arc":  # la poignée est du côté opposé à la corde
        z, y = bout, face
        x = np.cross(y, z)
        q, long = p @ x, p @ z
        loin = np.abs(long - (long.min() + long.max()) / 2) / np.ptp(long)
        if np.median(q[loin < .06]) < np.median(q[loin > .47]):  # la corde a peu de points
            y = -y
    elif genre == "bouclier":
        y, z = -bout, face
    else:
        raise SystemExit("genre inconnu : " + genre)
    return np.stack([np.cross(y, z), y, z])


def milieu(valeurs):
    return (valeurs.min() + valeurs.max()) / 2 if len(valeurs) else 0.


def trouver_la_main(p, genre, d, creux=0.):
    """Où passe la main. [d] : distance depuis le pommeau, le talon ou la crosse ; pour un
    bouclier, de combien elle est au-dessus du milieu."""
    bas, haut = p.min(0), p.max(0)
    centre = (bas + haut) / 2
    if genre in ("lame", "manche"):
        s = p[np.abs(p[:, 1] - bas[1] - d) < .05]
        return np.array([milieu(s[:, 0]), bas[1] + d, milieu(s[:, 2])])
    if genre == "tir":  # sous le fût, sans l'arc ni la corde
        s = p[(np.abs(p[:, 2] - bas[2] - d) < .05) & (np.abs(p[:, 0] - centre[0]) < .08)]
        return np.array([milieu(s[:, 0]), milieu(s[:, 1]), bas[2] + d])
    if genre == "arc":  # le milieu de la poignée, sans la corde
        s = p[(np.abs(p[:, 2] - centre[2] - d) < .05) & (p[:, 0] > centre[0])]
        return np.array([milieu(s[:, 0]), milieu(s[:, 1]), centre[2] + d])
    # Le dos de la planche, au bord, à 2 cm de la main. Un bouclier bombé : « creux » l'y fait entrer.
    bord = p[np.hypot(p[:, 0] - centre[0], p[:, 1] - centre[1]) > .3 * np.ptp(p[:, 1])]
    return np.array([centre[0], centre[1] + d, np.percentile(bord[:, 2], 3) - .02 + creux])


def placer(arme, ligne):
    genre = ligne["genre"]
    tour = orienter(points(arme), genre, mesurer(arme, ligne))
    p = points(arme) @ tour.T
    k = ligne["longueur"] / ECHELLE / np.ptp(p[:, 2 if genre in ("tir", "arc") else 1])
    gros = np.array(ligne.get("grossir", [1, 1, 1]))
    p *= k * gros
    m = np.eye(4)
    m[:3, :3] = np.diag(k * gros) @ tour
    m[:3, 3] = -trouver_la_main(p, genre, ligne.get("main", 0) / ECHELLE, ligne.get("creux", 0) / ECHELLE)
    arme.data.transform(Matrix(m.tolist()))
    arme.data.update()


def lire(image):
    a = np.empty(image.size[0] * image.size[1] * 4, "f4")
    image.pixels.foreach_get(a)
    return a.reshape(-1, 4)


def ecrire(image, couleurs):
    a = np.ones((image.size[0] * image.size[1], 4), "f4")
    a[:, :3] = np.clip(couleurs, 0, 1)
    image.pixels.foreach_set(a.ravel())
    image.update()
    image.pack()


def image_de(entree):
    """L'image qui nourrit cette entrée de la matière, ou None."""
    noeud = entree.links[0].from_node if entree.links else None
    while noeud is not None and noeud.type != "TEX_IMAGE":
        noeud = next((lien.from_node for e in noeud.inputs for lien in e.links), None)
    return noeud.image if noeud else None


def matieres(arme):
    for m in {s.material for s in arme.material_slots if s.material}:
        yield m, m.node_tree.nodes["Principled BSDF"]


def patiner(arme, ligne):
    """Jamais lisse ni vif : un poli minimal retiré, et le métal du modèle, sauf réglage."""
    vues = set()
    for image in bpy.data.images:
        cote = ligne.get("image", IMAGE)
        if max(image.size) > cote:
            k = cote / max(image.size)
            image.scale(max(1, round(image.size[0] * k)), max(1, round(image.size[1] * k)))
    mat, metal = ligne.get("mat", .42), ligne.get("metal", 1)
    vif, clair = ligne.get("ton", [1, 1])
    for _, p in matieres(arme):
        carte = image_de(p.inputs["Roughness"])
        if carte is None:
            p.inputs["Roughness"].default_value = max(p.inputs["Roughness"].default_value, mat)
            p.inputs["Metallic"].default_value = min(p.inputs["Metallic"].default_value, metal)
        elif carte.name not in vues:  # glTF : le rugueux en vert, le métal en bleu
            vues.add(carte.name)
            c = lire(carte)[:, :3]
            c[:, 1] = np.maximum(c[:, 1], mat)
            if image_de(p.inputs["Metallic"]) == carte:
                c[:, 2] *= metal
            ecrire(carte, c)
        fond = image_de(p.inputs["Base Color"])
        if fond is not None and fond.name not in vues and (vif, clair) != (1, 1):
            vues.add(fond.name)
            c = lire(fond)[:, :3]
            gris = c.mean(1, keepdims=True)
            ecrire(fond, (gris + (c - gris) * vif) * clair)


def forger(arme, ligne):
    """Du fer forgé sombre à la place d'un métal clair et poli : seules les parties grises
    (peu de couleur, assez claires) et les reflets roses du métal foncent, se salissent et
    deviennent mates ; le bois rouge et la pierre bleue restent tels quels. « forge » :
    [clarté gardée, rugosité au moins]."""
    clair, mat = ligne["forge"]
    vues = set()
    for _, p in matieres(arme):
        fond, carte = image_de(p.inputs["Base Color"]), image_de(p.inputs["Roughness"])
        if fond is None or fond.name in vues:
            continue
        vues.add(fond.name)
        c = lire(fond)[:, :3]
        gris = np.clip((.14 - (c.max(1) - c.min(1))) / .08, 0, 1) * np.clip((c.mean(1) - .18) / .15, 0, 1)
        rose = np.clip((np.minimum(c[:, 0], c[:, 2]) - c[:, 1] - .02) / .06, 0, 1)  # ni le bois ni la pierre
        gris = np.maximum(gris, rose)
        crasse = np.array([.15, .14, .12])
        sombre = c.mean(1, keepdims=True) * clair + crasse * (1 - clair) * .5  # sans sa teinte
        ecrire(fond, c + (sombre - c) * gris[:, None])
        if carte is not None and carte.name not in vues and tuple(carte.size) == tuple(fond.size):
            vues.add(carte.name)
            a = lire(carte)[:, :3]
            a[:, 1] = a[:, 1] + (np.maximum(a[:, 1], mat) - a[:, 1]) * gris
            a[:, 2] *= 1 - .6 * gris  # moins de reflet de miroir
            ecrire(carte, a)


def luire(arme, ligne):
    """La pierre luit : ce que l'image a de bleu, et lui seul, avec ses facettes. La force de
    la lueur se règle dans le jeu (pierre_du_baton.gd)."""
    for m, p in matieres(arme):
        fond = image_de(p.inputs["Base Color"])
        if fond is None:
            continue
        c = lire(fond)[:, :3]
        bleu = np.clip((np.minimum(c[:, 1], c[:, 2]) - c[:, 0] - .05) / .15, 0, 1)
        facettes = .25 + 1.5 * c.mean(1)
        lueur = bpy.data.images.new("pierre", *fond.size)
        ecrire(lueur, (bleu * facettes)[:, None] * np.array([ligne["pierre"]]))
        lueur.scale(*(cote // 2 for cote in fond.size))
        lueur.pack()
        n = m.node_tree.nodes.new("ShaderNodeTexImage")
        n.image = lueur
        m.node_tree.links.new(n.outputs["Color"], p.inputs["Emission Color"])
        p.inputs["Emission Strength"].default_value = 1


def taches(cote, graine):
    """Des taches de 0 à 1, grandes et petites mêlées : quatre bruits doux superposés."""
    rng = np.random.default_rng(graine)
    somme = np.zeros((cote, cote))
    for grain, poids in ((4, .45), (9, .3), (21, .17), (48, .08)):
        g = rng.random((grain + 1, grain + 1))
        x = np.linspace(0, grain, cote)
        i = np.minimum(x.astype(int), grain - 1)
        f = x - i
        f = f * f * (3 - 2 * f)
        lignes = g[i] * (1 - f)[:, None] + g[i + 1] * f[:, None]
        somme += poids * (lignes[:, i] * (1 - f) + lignes[:, i + 1] * f)
    return somme


def rouiller(arme, ligne):
    """Du fer rouillé : tout le métal terni, sali et mat, puis des plaques brunes aux bords
    fondus, plus sombres par endroits. Le cuir et le bois ne changent pas. « rouille » : la
    part du métal qu'elles couvrent (0 à 1)."""
    part = ligne["rouille"]
    rouille, croute = np.array([.33, .15, .06]), np.array([.17, .08, .04])
    vues = set()
    for _, p in matieres(arme):
        fond, carte = image_de(p.inputs["Base Color"]), image_de(p.inputs["Roughness"])
        if fond is None or fond.name in vues:
            continue
        vues.add(fond.name)
        l, h = fond.size
        a = lire(carte)[:, :3] if carte is not None and tuple(carte.size) == (l, h) else None
        metal = np.clip(a[:, 2] * 1.5, 0, 1) if a is not None else np.ones(l * h)
        t = taches(max(l, h), 7)[:h, :l].reshape(-1)
        seuil = np.quantile(t, 1 - part)
        m = np.clip((t - seuil) / .12 + .5, 0, 1)
        m = m * m * (3 - 2 * m) * metal
        brun = rouille + (croute - rouille) * taches(max(l, h), 11)[:h, :l].reshape(-1, 1)
        c = lire(fond)[:, :3]
        clarte = c.mean(1, keepdims=True)
        # Tout le fer d'abord : terni, sali de crasse brune, plus d'éclat nulle part.
        crasse = np.array([.16, .14, .12]) + .06 * taches(max(l, h), 3)[:h, :l].reshape(-1, 1)
        fer = c + (c * .42 + crasse * .45 - c) * metal[:, None]
        ecrire(fond, fer * (1 - m[:, None]) + brun * (.6 + .8 * clarte) * m[:, None])
        if a is not None and carte.name not in vues:
            vues.add(carte.name)
            a[:, 1] = a[:, 1] + (np.maximum(a[:, 1], .72 + .25 * m) - a[:, 1]) * metal  # rugueux
            a[:, 2] *= 1 - metal * (.45 + .45 * m)  # le métal s'éteint, sous la rouille plus encore
            ecrire(carte, a)


def fissurer(arme, ligne):
    """Pour chaque matière, une image de fissures : le fond en rouge, leurs bords en vert.
    Tirées de la place des points et non du dépliage : même finesse sur toute l'arme."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device, scene.cycles.samples = "CPU", 4
    scene.render.threads_mode, scene.render.threads = "FIXED", int(os.environ.get("FILS", "4"))
    cartes, avant = {}, {}
    for m, p in matieres(arme):
        t = m.node_tree
        sortie = next(n for n in t.nodes if n.type == "OUTPUT_MATERIAL")
        avant[m] = sortie.inputs["Surface"].links[0].from_socket

        def noeud(genre, **valeurs):
            n = t.nodes.new(genre)
            for cle, v in valeurs.items():
                setattr(n, cle, v)
            return n

        place = noeud("ShaderNodeTexCoord")
        trouble = noeud("ShaderNodeTexNoise")
        for entree, v in (("Scale", 13), ("Detail", 8), ("Roughness", .68)):  # des cassures, pas des courbes
            trouble.inputs[entree].default_value = v
        t.links.new(place.outputs["Object"], trouble.inputs["Vector"])
        tordu = noeud("ShaderNodeVectorMath", operation="MULTIPLY_ADD")
        tordu.inputs[1].default_value = (.13, .13, .13)
        t.links.new(trouble.outputs["Color"], tordu.inputs[0])
        t.links.new(place.outputs["Object"], tordu.inputs[2])
        mailles = noeud("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE")
        mailles.inputs["Scale"].default_value = ligne.get("fissures", 15)
        t.links.new(tordu.outputs[0], mailles.inputs["Vector"])
        plaques = noeud("ShaderNodeTexNoise")
        plaques.inputs["Scale"].default_value = 3.2
        t.links.new(place.outputs["Object"], plaques.inputs["Vector"])

        def seuil(source, debut, fin):  # 1 en deçà de debut, 0 au-delà de fin
            r = noeud("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
            for i, v in enumerate((debut, fin, 1, 0), 1):
                r.inputs[i].default_value = v
            t.links.new(source, r.inputs[0])
            return r.outputs[0]

        zone = seuil(plaques.outputs[0], .40, .58)  # par endroits, et qui se perdent
        rvb = noeud("ShaderNodeCombineColor")
        for i, large in enumerate((.018, .11)):
            fois = noeud("ShaderNodeMath", operation="MULTIPLY")
            t.links.new(seuil(mailles.outputs["Distance"], .003, large), fois.inputs[0])
            t.links.new(zone, fois.inputs[1])
            t.links.new(fois.outputs[0], rvb.inputs[i])
        lueur = noeud("ShaderNodeEmission")
        t.links.new(rvb.outputs[0], lueur.inputs["Color"])
        t.links.new(lueur.outputs[0], sortie.inputs["Surface"])
        fond = image_de(p.inputs["Base Color"])
        cartes[m] = bpy.data.images.new("fissures_" + m.name, *(fond.size if fond else (IMAGE, IMAGE)))
        cible = noeud("ShaderNodeTexImage", image=cartes[m])
        t.nodes.active = cible
        cible.select = True
    bpy.ops.object.bake(type="EMIT", margin=4)
    for m, prise in avant.items():
        sortie = next(n for n in m.node_tree.nodes if n.type == "OUTPUT_MATERIAL")
        m.node_tree.links.new(prise, sortie.inputs["Surface"])
    return cartes


def bruler(arme, ligne):
    """La version du combat final : noire et brûlée, violette seulement au fond des fissures."""
    cartes = fissurer(arme, ligne)
    faites = {}
    for m, p in matieres(arme):
        f = lire(cartes[m])[:, :3]
        fond = image_de(p.inputs["Base Color"])
        if fond is not None and fond.name not in faites:
            faites[fond.name] = True
            c = lire(fond)[:, :3]
            gris = c.mean(1, keepdims=True)
            gris = np.clip(.5 + (gris - gris.mean()) * 1.5, .03, 1) * .17  # tout au même noir, son grain reste
            ecrire(fond, (gris * np.array([[.92, .90, 1.04]]) + (c - c.mean(1, keepdims=True)) * .10) * (1 - .8 * f[:, 1:2]))
        elif fond is None:
            p.inputs["Base Color"].default_value = (.03, .028, .036, 1)
        ecrire(cartes[m], (f[:, :1] + .10 * f[:, 1:2] ** 2) * VIOLET)  # la braise au fond, un reflet sur les bords
        n = m.node_tree.nodes.new("ShaderNodeTexImage")
        n.image = cartes[m]
        m.node_tree.links.new(n.outputs["Color"], p.inputs["Emission Color"])
        p.inputs["Emission Strength"].default_value = ligne.get("lueur", 1.6)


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


def sortir(arme, ligne, nom, dossier):
    arme.name = arme.data.name = nom
    # L’export attend le repère de Blender.
    arme.data.transform(VERS_GLTF.inverted())
    fichier = os.path.join(dossier, nom + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    arme.select_set(True)
    bpy.ops.export_scene.gltf(filepath=fichier, export_format="GLB", use_selection=True,
                              export_image_format="JPEG", export_image_quality=88, export_animations=False)
    arme.data.transform(VERS_GLTF)
    if ligne.get("decoupe"):
        decouper(fichier)
    p = points(arme) * ECHELLE
    print("fait :", nom, os.path.getsize(fichier) // 1024, "Ko,", len(arme.data.polygons), "faces, en mètres de",
          p.min(0).round(2).tolist(), "à", p.max(0).round(2).tolist())


def fabriquer(ligne, dossier):
    arme = ouvrir(ligne)
    placer(arme, ligne)
    patiner(arme, ligne)
    if "forge" in ligne:
        forger(arme, ligne)
    if "pierre" in ligne:
        luire(arme, ligne)
    if "rouille" in ligne:
        rouiller(arme, ligne)
    sortir(arme, ligne, ligne["id"], dossier)
    if ligne.get("neant", True):
        bruler(arme, ligne)
        sortir(arme, ligne, ligne["id"] + "_neant", dossier)


if __name__ == "__main__":
    suite = [a for a in sys.argv[1:] if a != "--"]
    vers = SORTIE
    if "--vers" in suite:
        i = suite.index("--vers")
        vers = suite[i + 1]
        del suite[i:i + 2]
    os.makedirs(vers, exist_ok=True)
    with open(os.environ.get("ARMES_LIGNES", LIGNES), encoding="utf-8") as f:
        lignes = [x for x in json.load(f)["armes"] if "modele" in x and (not suite or x["id"] in suite)]
    manque = set(suite) - {x["id"] for x in lignes}
    if manque:
        raise SystemExit("aucune ligne avec un modèle pour : " + ", ".join(sorted(manque)))
    for x in lignes:
        fabriquer(x, vers)
