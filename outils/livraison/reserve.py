#!/usr/bin/python3 -I
"""reserve.py <projet> : ce que rien dans le jeu ne peut charger, dans les dossiers de reserve.txt. Montre, n'écarte rien.

fabriquer.py s'en sert sur la copie d'export. Un fichier est gardé au moindre doute :
- un texte du jeu (script, scène, donnée, ombrage, réglage) donne son chemin, son uid, son nom, ou son nom sans extension ;
- un texte fabrique un chemin qui mène à lui (« assets/sons/niveau/rise0%d.wav », ou un dossier seul) ;
- un fichier gardé s'en sert : images et .bin d'un modèle, chemins écrits dans une ressource, fichiers nommés par un .import.
Les mots d'explication (clés « _… » des données, lignes de commentaire) ne chargent rien : ils ne comptent pas."""
import json, os, re, struct, sys
from pathlib import Path

ICI = Path(__file__).resolve().parent
TEXTES = (".gd", ".tscn", ".tres", ".json", ".godot", ".gdshader", ".gdshaderinc", ".cfg", ".txt")
IMAGES = ("png", "jpg", "jpeg", "webp")
## Il cherche les anciens modèles à l'écran, pour les essais : il nomme leurs dossiers sans rien charger.
SANS_COMPTER = {"scripts/anciens_affiches.gd",
                "scripts/bdd/data/modeles_a_noter.json"}  # la liste à noter : un modèle absent du paquet y est sauté


def dossiers():
    return [l.strip() for l in (ICI / "reserve.txt").read_text().split("\n") if l.strip() and not l.startswith("#")]


def _sans_les_mots(rel, t):
    if rel.endswith(".json"):
        return re.sub(r'"_[^"]*"\s*:\s*"(?:[^"\\]|\\.)*"\s*,?', "", t)
    if rel.endswith(".gd"):
        return re.sub(r"(?m)^\s*#.*$", "", t)
    return t


def _ce_dont_il_se_sert(racine, rel, autres):
    """Les fichiers de [autres] dont ce modèle ou cette ressource a besoin."""
    d, p, vus = os.path.dirname(rel), os.path.join(racine, rel), set()
    voisins = {x for x in autres if os.path.dirname(x) == d}
    doc = None
    if rel.endswith(".glb"):
        with open(p, "rb") as f:
            tete = f.read(20)
            if tete[:4] == b"glTF":
                doc = json.loads(f.read(struct.unpack("<I", tete[12:16])[0]))
    elif rel.endswith(".gltf"):
        doc = json.load(open(p, encoding="utf-8"))
    if doc:
        for x in doc.get("images", []) + doc.get("buffers", []):
            if x.get("uri") and not x["uri"].startswith("data:"):
                vus.add(os.path.normpath(os.path.join(d, x["uri"].replace("%20", " "))))
    if rel.endswith((".glb", ".gltf")):
        tige = os.path.basename(rel).split(".")[0] + "_"  # « coin.gltf.glb » donne « coin_texture.png »
        vus |= {x for x in voisins if os.path.basename(x).startswith(tige) and x.rsplit(".", 1)[-1] in IMAGES}
    elif rel.endswith((".fbx", ".obj", ".dae", ".blend")):
        vus |= voisins  # leurs liens ne se lisent pas ici : tout le dossier reste
    elif rel.endswith((".res", ".scn")):
        vus |= {m.decode() for m in re.findall(rb"res://([\w\-/. ()]+\.\w+)", open(p, "rb").read())}
    if os.path.isfile(p + ".import"):
        vus |= set(re.findall(r'res://([^"]+)', open(p + ".import", errors="replace").read()))
    return vus & autres


def jamais_charges(racine, sous):
    """Les fichiers de [sous] (des dossiers) que rien ne charge, chemins relatifs, triés."""
    tous = set()
    for d, ds, fs in os.walk(racine):
        ds[:] = [x for x in ds if x != ".godot"]
        rel = os.path.relpath(d, racine)
        tous |= {os.path.normpath(os.path.join(rel, f)) for f in fs if not f.endswith((".import", ".uid"))}
    textes = [r for r in tous if r.endswith(TEXTES) and r not in SANS_COMPTER]
    tout = "\n".join(_sans_les_mots(r, open(os.path.join(racine, r), errors="replace").read()) for r in textes)
    mots = set(re.findall(r"[\w.\-()]+", tout))
    uids = set(re.findall(r"uid://\w+", tout))
    fabriques = {m.group(1) for m in re.finditer(r'((?:assets|scenes)/[\w\-/(). ]*?)(?="|%|\{)', tout)}
    fichiers = {r for r in tous if not r.endswith(TEXTES)}

    def nomme(r):
        nom = os.path.basename(r)
        if r in tout or nom in tout or nom.rsplit(".", 1)[0] in mots:
            return True
        i = os.path.join(racine, r + ".import")
        if os.path.isfile(i):
            m = re.search(r'uid="(uid://\w+)"', open(i, errors="replace").read())
            if m and m.group(1) in uids:
                return True
        # « assets/ » tout seul ne dit rien : il faut au moins un dossier de plus.
        return any(r.startswith(f) for f in fabriques if f.count("/") >= 2)

    dedans = {r for r in fichiers if any(r.startswith(s + "/") for s in sous)}
    gardes = (fichiers - dedans) | {r for r in dedans if nomme(r)}
    pile = list(gardes)
    while pile:
        for x in _ce_dont_il_se_sert(racine, pile.pop(), dedans) - gardes:
            gardes.add(x)
            pile.append(x)
    return sorted(dedans - gardes)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print(__doc__)
        sys.exit(2)
    seuls = jamais_charges(sys.argv[1], dossiers())
    print("\n".join(seuls))
    print(f"{len(seuls)} fichiers, {sum(os.path.getsize(os.path.join(sys.argv[1], r)) for r in seuls) / 1e6:.1f} Mo")
