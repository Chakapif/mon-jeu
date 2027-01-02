#!/usr/bin/env python3
"""Ecrit assets/CATALOGUE.md : la banque d'assets (assets/ et banque/).

Usage : python3 outils/catalogue_assets.py
"Utilise" = le fichier est cite (chemin res://) par le jeu, ou par un fichier
lui-meme utilise. Les tests et les scripts de outils/ ne comptent pas.
Demande un reglage local : voir outils/banque/lignes_sautees.py.
"""
import collections
import json
import os
import re
import struct
import subprocess
import sys
from urllib.parse import unquote

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(RACINE, "outils", "banque"))
import lignes_sautees  # noqa: E402

saute = lignes_sautees.lire()
MODELES = (".glb", ".gltf", ".fbx", ".obj", ".dae")
IMAGES = (".png", ".jpg", ".svg", ".webp")
SONS = (".ogg", ".wav", ".mp3")
POLICES = (".ttf", ".otf")
TYPES = ("Personnages", "Créatures", "Armes", "Bâtiments", "Nature", "Objets")
ARMES = r"sword|axe|dagger|shield|staff|bow|arrow|quiver|wand|blade|spear|hammer|catapult|ballista"
BATIMENTS = r"wall|floor|stair|pillar|column|door|arch|bridge|roof|house|castle|tower|mill|barracks|market|farm|fence|gate|well|mine|lumber"
NATURE = r"tree|bush|rock|grass|mountain|hill|forest|water|river|log|stump"

os.chdir(RACINE)
suivis = subprocess.run(["git", "ls-files", "-z"], capture_output=True, text=True, check=True).stdout.split("\0")
fichiers = {f for f in suivis if os.path.isfile(f)}
banque = [f for f in fichiers if f.startswith("banque/")]


def references(chemin):
    """Fichiers du depot cites par ce fichier."""
    ext = os.path.splitext(chemin)[1].lower()
    trouves = []
    if ext in (".gltf", ".glb"):
        with open(chemin, "rb") as f:
            donnees = f.read()
        if ext == ".glb":
            donnees = donnees[20:20 + struct.unpack("<I", donnees[12:16])[0]]
        modele = json.loads(donnees)
        for element in modele.get("images", []) + modele.get("buffers", []):
            uri = element.get("uri", "")
            if uri and not uri.startswith("data:"):
                trouves.append(os.path.normpath(os.path.join(os.path.dirname(chemin), unquote(uri))))
    elif ext in (".gd", ".tscn", ".tres", ".json", ".gdshader", ".godot", ".cfg"):
        with open(chemin, encoding="utf-8", errors="replace") as f:
            texte = f.read()
        for cible in re.findall(r"res://([^\"'\n)]+)", texte):
            if cible.endswith("/"):  # dossier : prereglages d'effets, par exemple
                trouves += [f for f in fichiers if f.startswith(cible)]
            else:
                trouves.append(cible)
    return [t for t in trouves if t in fichiers]


a_voir = [f for f in fichiers
          if not f.startswith(("assets/", "banque/", "outils/"))
          and not os.path.basename(f).startswith("test_")
          and "/bench/" not in f]
utilises = set()
while a_voir:
    for cible in references(a_voir.pop()):
        if cible not in utilises:
            utilises.add(cible)
            a_voir.append(cible)


def pack(chemin):
    morceaux = chemin.split("/")
    if morceaux[0] == "banque":
        return "/".join(morceaux[:3])
    return "/".join(morceaux[:3 if len(morceaux) > 3 else 2])


def licence(nom_pack):
    if "polices/" in nom_pack:
        return "SIL OFL 1.1"
    if nom_pack.startswith("assets/icones"):
        return "CC BY 3.0 (auteurs à citer, voir `icones/CREDITS.md`)"
    if nom_pack == "assets/carte":
        return "fabriquée par le projet (`outils/generer_carte.gd`)"
    if nom_pack == "assets/carte/parchemin":
        return "fabriquée par le projet (`outils/textures_carte.py`)"
    if nom_pack == "assets/mondes/temoin":
        return "fabriquée par le projet (`outils/mondes/images.py`)"
    if nom_pack == "assets/lieux/arene_vide":
        return "fabriquée par le projet (`outils/arene_vide.py`)"
    if nom_pack == "assets/creatures/infernal":
        return "fabriquée par le projet (`outils/fabriquer_infernal.py`)"
    for fichier in ("License.txt", "License_Standard.txt", "LICENSE", "LICENSE.txt"):
        chemin = f"{nom_pack}/{fichier}"
        if chemin in fichiers:
            with open(chemin, encoding="utf-8", errors="replace") as f:
                texte = f.read().lower()
            if "cc-by-sa 4.0" in texte:
                return f"CC-BY-SA 4.0 (auteurs à citer, à partager sous la même licence, voir `{chemin}`)"
            for version in ["3.0", "4.0"]:  # à regarder d'abord : un assemblage peut aussi contenir du CC0
                if f"cc-by {version}" in texte:
                    return f"CC-BY {version} (auteurs à citer, voir `{chemin}`)"
            if "cc0" in texte or "creative commons zero" in texte:
                return "CC0"
            if "mit license" in texte:
                return "MIT"
            return f"voir `{chemin}`"
    if f"{nom_pack}/SOURCES.md" in fichiers:
        return f"par fichier, voir `{nom_pack}/SOURCES.md`"
    return "à vérifier (pas de fichier de licence dans le pack)"


def type_modele(chemin, nom):
    nom = nom.lower()
    if "/skeletons/characters/" in chemin.lower() or chemin.startswith("assets/creatures/"):
        return "Créatures"
    if re.search(r"/(characters|animations)/|/(marchande?|maitre)_", chemin, re.I):
        return "Personnages"
    if "/tiles/" in chemin or "/forest/" in chemin:
        return "Nature"
    if re.search(ARMES, nom) and not re.search(r"bowl", nom):
        return "Armes"
    if re.search(NATURE, nom) and "/dungeon/" not in chemin:
        return "Nature"
    if "/medieval/" in chemin or re.search(BATIMENTS, nom):
        return "Bâtiments"
    return "Objets"


modeles = collections.defaultdict(lambda: {"formats": set(), "utilise": False})
autres = collections.defaultdict(lambda: collections.defaultdict(list))
for chemin in sorted(fichiers):
    if not chemin.startswith(("assets/", "banque/")) or saute(chemin):
        continue
    base, ext = os.path.splitext(os.path.basename(chemin))
    ext = ext.lower()
    if ext in MODELES:
        nom = base[:-5] if base.endswith(".gltf") else base
        fiche = modeles[(pack(chemin), type_modele(chemin, nom), nom)]
        fiche["formats"].add(ext[1:])
        fiche["utilise"] |= chemin in utilises
    else:
        for genre, extensions in (("sons", SONS), ("images", IMAGES), ("polices", POLICES)):
            if ext in extensions:
                autres[pack(chemin)][genre].append(chemin in utilises)

lignes = [
    "# Catalogue de la banque d'assets",
    "",
    "Fichier généré par `python3 outils/catalogue_assets.py` : ne pas le modifier à la main,",
    "le relancer après un ajout. **Utilisé** = cité par le jeu ; le reste est en réserve.",
    "Les noms sont ceux des fichiers, sans extension. Le classement par type est déduit du nom.",
    "",
    "## Modèles 3D",
]
for nom_pack in sorted({cle[0] for cle in modeles}):
    du_pack = {cle: fiche for cle, fiche in modeles.items() if cle[0] == nom_pack}
    nb = sum(f["utilise"] for f in du_pack.values())
    lignes += ["", f"### `{nom_pack}`", "",
               f"Licence : {licence(nom_pack)}. {len(du_pack)} modèles, dont {nb} utilisés."]
    for genre in TYPES:
        du_type = {cle[2]: fiche for cle, fiche in du_pack.items() if cle[1] == genre}
        if not du_type:
            continue
        lignes += ["", f"#### {genre} ({len(du_type)})", ""]
        for etat, voulu in (("Utilisé dans le jeu", True), ("En réserve", False)):
            par_formats = collections.defaultdict(list)
            for nom, fiche in sorted(du_type.items()):
                if fiche["utilise"] == voulu:
                    par_formats[", ".join(sorted(fiche["formats"]))].append(nom)
            for formats, noms in sorted(par_formats.items()):
                lignes.append(f"- {etat} ({formats}) : " + ", ".join(f"`{n}`" for n in noms))

lignes += ["", "## Sons, images et polices", "",
           "| Pack | Contenu | Utilisés | En réserve | Licence |", "|---|---|---|---|---|"]
for nom_pack in sorted(autres):
    for genre, etats in sorted(autres[nom_pack].items()):
        lignes.append(f"| `{nom_pack}` | {genre} | {sum(etats)} | {len(etats) - sum(etats)} | {licence(nom_pack)} |")
if not banque:
    lignes += ["", "Le dossier `banque/` n'existe pas encore."]

with open("assets/CATALOGUE.md", "w", encoding="utf-8") as f:
    f.write("\n".join(lignes) + "\n")
print(f"{len(modeles)} modèles, {len(utilises)} fichiers utilisés")
