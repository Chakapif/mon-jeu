#!/usr/bin/env python3
"""cuire_lieu.py <lieu…> : fabrique la scène d'un lieu fait de plusieurs modèles, légère à dessiner.

    python3 outils/mondes/cuire_lieu.py village abbaye

Lit outils/mondes/lieux/<lieu>.json (en mètres, autour du milieu du lieu ; z vers le sud) :
  batiments : « modele » (assets/village/), x, z, y, cap_deg ; « loin » : sa version légère
  petits    : « modele » (outils/mondes/lieux/modeles/), x, z, y, cap_deg ; « bloque » : on ne le traverse pas
  images    : le côté, en pixels, de la place de chaque modèle dans l'image commune (256 sinon)
  feux, fumees, pres_m, petits_vus_m, vu_m : voir scripts/monde/decor_de_lieu.gd
Écrit :
  assets/village/<lieu>_loin.glb   : tous les bâtiments légers en un seul dessin ; c'est aussi lui qui bloque
  assets/village/<lieu>_petits.glb : tous les petits objets en un seul dessin, et leurs boîtes
  scenes/mondes/<lieu>.tscn        : la scène que lieux.json pose
Il faut Python avec numpy et Pillow. Un modèle n'a qu'un maillage, une matière, et des UV entre 0 et 1.
"""
import io, json, math, os, struct, sys
import numpy as np
from PIL import Image

RACINE = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
RECETTES = os.path.join(RACINE, "outils/mondes/lieux")
SORTIE = "assets/village"
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NOMBRES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}


def lire(chemin):
    """Un .glb d'un seul maillage : points, normales, uv, faces, images (couleur, relief, matière) et facteurs."""
    b = open(chemin, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    corps = b[28 + n:]
    if len(j["meshes"]) != 1 or len(j["meshes"][0]["primitives"]) != 1 or len(j["nodes"]) != 1 \
            or {"translation", "rotation", "scale", "matrix"} & set(j["nodes"][0]):
        sys.exit(f"{chemin} : il faut un seul maillage, une seule matière, un nœud sans déplacement")
    p = j["meshes"][0]["primitives"][0]

    def tableau(i):
        a, v = j["accessors"][i], j["bufferViews"][j["accessors"][i]["bufferView"]]
        t, c = TYPES[a["componentType"]], NOMBRES[a["type"]]
        debut = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        pas = v.get("byteStride", 0) or c * t().itemsize
        brut = np.ndarray((a["count"], c), t, corps, debut, (pas, t().itemsize))
        return brut.copy()

    def image(texture):
        if texture is None:
            return None
        v = j["bufferViews"][j["images"][j["textures"][texture["index"]]["source"]]["bufferView"]]
        d = v.get("byteOffset", 0)
        return Image.open(io.BytesIO(corps[d:d + v["byteLength"]])).convert("RGB")

    m = j["materials"][0]
    r = m["pbrMetallicRoughness"]
    a = p["attributes"]
    return {"points": tableau(a["POSITION"]), "normales": tableau(a["NORMAL"]), "uv": tableau(a["TEXCOORD_0"]),
            "faces": tableau(p["indices"]).reshape(-1, 3).astype(np.uint32),
            "couleur": image(r.get("baseColorTexture")), "relief": image(m.get("normalTexture")),
            "matiere": image(r.get("metallicRoughnessTexture")),
            "rugueux": r.get("roughnessFactor", 1.0), "metal": r.get("metallicFactor", 1.0)}


def placer(m, piece):
    """Le modèle à sa place : le même sens que Godot (Basis autour de Y)."""
    a = math.radians(piece.get("cap_deg", 0.0))
    c, s = math.cos(a), math.sin(a)
    tour = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]], np.float32)
    ou = np.array([piece["x"], piece.get("y", 0.0), piece["z"]], np.float32)
    return m["points"] @ tour.T + ou, m["normales"] @ tour.T


def ranger(cotes):
    """Range des carrés (puissances de deux), du plus grand au plus petit : leurs places, largeur, hauteur."""
    unite = min(cotes.values())
    places, n = {}, 0
    for nom in sorted(cotes, key=lambda k: (-cotes[k], k)):
        x = sum(((n >> (2 * i)) & 1) << i for i in range(12))
        y = sum(((n >> (2 * i + 1)) & 1) << i for i in range(12))
        places[nom] = (x * unite, y * unite)
        n += (cotes[nom] // unite) ** 2
    large = max(places[k][0] + cotes[k] for k in cotes)
    haut = max(places[k][1] + cotes[k] for k in cotes)
    return places, *(1 << math.ceil(math.log2(v)) for v in (large, haut))


def reunir(pieces, modeles, cotes, avec_matiere):
    """Un seul maillage et une seule image pour toutes les pièces."""
    noms = {p["modele"] for p in pieces}
    cotes = {k: cotes.get(k, 256) for k in noms}
    places, L, H = ranger(cotes)
    images = {"couleur": Image.new("RGB", (L, H), (70, 64, 56)), "relief": Image.new("RGB", (L, H), (128, 128, 255))}
    if avec_matiere:
        images["matiere"] = Image.new("RGB", (L, H), (255, 235, 0))
    for k in sorted(noms):
        m, c = modeles[k], cotes[k]
        for sorte in images:
            i = m[sorte]
            if i is None and sorte == "matiere":  # pas d'image : la même valeur partout
                i = Image.new("RGB", (c, c), (255, round(255 * m["rugueux"]), round(255 * m["metal"])))
            elif sorte == "matiere":
                r, v, b = i.split()
                i = Image.merge("RGB", (r, v.point(lambda x, f=m["rugueux"]: round(x * f)), b.point(lambda x, f=m["metal"]: round(x * f))))
            images[sorte].paste(i.resize((c, c), Image.LANCZOS), places[k])
    P, N, U, F, n = [], [], [], [], 0
    for piece in pieces:
        k = piece["modele"]
        m = modeles[k]
        p, q = placer(m, piece)
        P.append(p); N.append(q)
        # un demi-pixel de marge : le voisin ne bave pas
        U.append((np.clip(m["uv"], .5 / cotes[k], 1 - .5 / cotes[k]) * cotes[k] + places[k]) / (L, H))
        F.append(m["faces"] + n)
        n += len(p)
    return {"points": np.concatenate(P), "normales": np.concatenate(N), "uv": np.concatenate(U), "faces": np.concatenate(F), "images": images}


def ecrire(chemin, nom, m, deux_faces, blocs=()):
    """Un .glb : le maillage, et une boîte invisible par bloc (« -convcolonly », lu par l'import de Godot)."""
    j = {"asset": {"version": "2.0", "generator": "cuire_lieu.py"}, "scene": 0, "scenes": [{"nodes": []}], "nodes": [], "meshes": [],
         "accessors": [], "bufferViews": [], "buffers": [{}], "images": [], "textures": [], "samplers": [{}]}
    corps = bytearray()

    def vue(donnees, cible=None):
        corps.extend(b"\0" * (-len(corps) % 4))
        j["bufferViews"].append({"buffer": 0, "byteOffset": len(corps), "byteLength": len(donnees), **({"target": cible} if cible else {})})
        corps.extend(donnees)
        return len(j["bufferViews"]) - 1

    def tableau(t, genre, bornes=False, cible=34962):
        t = np.ascontiguousarray(t)
        a = {"bufferView": vue(t.tobytes(), cible), "componentType": 5125 if t.dtype == np.uint32 else 5126, "count": t.size if genre == "SCALAR" else len(t), "type": genre}
        if bornes:
            a["min"], a["max"] = t.min(0).tolist(), t.max(0).tolist()
        j["accessors"].append(a)
        return len(j["accessors"]) - 1

    def noeud(nom_du_noeud, primitive):
        j["meshes"].append({"name": nom_du_noeud.split("-")[0], "primitives": [primitive]})
        j["nodes"].append({"name": nom_du_noeud, "mesh": len(j["meshes"]) - 1})
        j["scenes"][0]["nodes"].append(len(j["nodes"]) - 1)

    textures = {}
    for sorte, image in m["images"].items():
        f = io.BytesIO()
        image.save(f, "JPEG", quality=90, subsampling=0)
        j["images"].append({"name": sorte, "mimeType": "image/jpeg", "bufferView": vue(f.getvalue())})
        j["textures"].append({"source": len(j["images"]) - 1, "sampler": 0})
        textures[sorte] = {"index": len(j["textures"]) - 1}
    r = {"baseColorTexture": textures["couleur"], "metallicFactor": 0.0, "roughnessFactor": 0.92}
    if "matiere" in textures:
        r.update(metallicRoughnessTexture=textures["matiere"], metallicFactor=1.0, roughnessFactor=1.0)
    j["materials"] = [{"name": nom.split("-")[0], "doubleSided": deux_faces, "normalTexture": textures["relief"], "pbrMetallicRoughness": r}]
    noeud(nom, {"attributes": {"POSITION": tableau(m["points"].astype(np.float32), "VEC3", True), "NORMAL": tableau(m["normales"].astype(np.float32), "VEC3"),
                               "TEXCOORD_0": tableau(m["uv"].astype(np.float32), "VEC2")}, "indices": tableau(m["faces"].reshape(-1), "SCALAR", cible=34963), "material": 0})
    coins = np.array([[x, y, z] for x in (0, 1) for y in (0, 1) for z in (0, 1)], np.float32)
    faces = np.array([[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1], [2, 3, 7], [2, 7, 6], [0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3]], np.uint32)
    for i, (piece, modele) in enumerate(blocs):
        lo, hi = modele["points"].min(0), modele["points"].max(0)
        boite, _ = placer({"points": lo + coins * (hi - lo), "normales": coins}, piece)
        noeud("bloc_%d_%s-convcolonly" % (i + 1, piece["modele"]),
              {"attributes": {"POSITION": tableau(boite.astype(np.float32), "VEC3", True)}, "indices": tableau(faces.reshape(-1), "SCALAR", cible=34963)})
    corps.extend(b"\0" * (-len(corps) % 4))
    j["buffers"][0]["byteLength"] = len(corps)
    t = json.dumps(j, separators=(",", ":")).encode()
    t += b" " * (-len(t) % 4)
    with open(chemin, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(t) + len(corps)) + struct.pack("<I4s", len(t), b"JSON") + t + struct.pack("<I4s", len(corps), b"BIN\0") + corps)
    print(f"{os.path.relpath(chemin, RACINE)} : {len(m['faces'])} triangles, image {'x'.join(map(str, m['images']['couleur'].size))}, {len(corps) // 1024} Ko, {len(blocs)} boîtes")


def ecrire_la_scene(lieu, recette):
    """La scène du lieu. Les modèles y sont des ressources : pays_voisin.gd peut donc les lire d'avance."""
    ids, tete = {}, ['[gd_scene format=3]', '', '[ext_resource type="Script" path="res://scripts/monde/decor_de_lieu.gd" id="script"]']

    def modele(nom):
        if nom not in ids:
            ids[nom] = nom
            tete.append(f'[ext_resource type="PackedScene" path="res://{SORTIE}/{nom}.glb" id="{nom}"]')
        return f'ExtResource("{nom}")'

    n = lambda v: "%g" % (round(v, 6) + 0.0)
    nom = lieu.capitalize()
    corps = ["", f"; Fabriquée par outils/mondes/cuire_lieu.py d'après outils/mondes/lieux/{lieu}.json : changer la recette, pas ce fichier.",
             f'[node name="{nom}" type="Node3D"]', 'script = ExtResource("script")']
    for champ in ("pres_m", "petits_vus_m", "vu_m"):
        if champ in recette:
            corps.append(f"{champ} = {float(recette[champ])}")
    for champ in ("feux", "fumees"):
        if recette.get(champ):
            corps.append(f"{champ} = Array[Dictionary]({json.dumps(recette[champ], ensure_ascii=False)})")
    corps += ["", f'[node name="Loin" parent="." instance={modele(lieu + "_loin")}]', "", '[node name="Pres" type="Node3D" parent="."]']
    for b in recette["batiments"]:
        a = math.radians(b.get("cap_deg", 0.0))
        c, s = math.cos(a), math.sin(a)
        t = [c, 0, s, 0, 1, 0, -s, 0, c, b["x"], b.get("y", 0.0), b["z"]]
        corps += ["", f'[node name="{b["modele"]}" parent="Pres" instance={modele(b["modele"])}]', f"transform = Transform3D({', '.join(map(n, t))})"]
    if recette.get("petits"):
        corps += ["", f'[node name="Petits" parent="." instance={modele(lieu + "_petits")}]']
    with open(os.path.join(RACINE, "scenes/mondes", lieu + ".tscn"), "w", encoding="utf8") as f:
        f.write("\n".join(tete + corps) + "\n")


def cuire(lieu):
    recette = json.load(open(os.path.join(RECETTES, lieu + ".json"), encoding="utf8"))
    cotes = recette.get("images", {})
    ouvrir = lambda nom: lire(os.path.join(RECETTES, "modeles", nom + ".glb"))
    loin = [{**b, "modele": b["loin"]} for b in recette["batiments"]]
    m = reunir(loin, {b["modele"]: ouvrir(b["modele"]) for b in loin}, cotes, False)
    ecrire(os.path.join(RACINE, SORTIE, lieu + "_loin.glb"), "Loin-col", m, True)
    petits = recette.get("petits", [])
    if petits:
        modeles = {p["modele"]: ouvrir(p["modele"]) for p in petits}
        ecrire(os.path.join(RACINE, SORTIE, lieu + "_petits.glb"), "Petits", reunir(petits, modeles, cotes, True), True,
               [(p, modeles[p["modele"]]) for p in petits if p.get("bloque")])
    ecrire_la_scene(lieu, recette)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    for lieu in sys.argv[1:]:
        cuire(lieu)
